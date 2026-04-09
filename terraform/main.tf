# ===================================================================
# GKE Inference Gateway & vLLM Infrastructure (Terraform)
# ===================================================================

terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "project_id" {
  description = "The GCP Project ID"
  type        = string
}

variable "region" {
  description = "GCP Region (e.g., us-central1)"
  type        = string
  default     = "us-central1"
}

variable "cluster_name" {
  description = "GKE Cluster Name"
  type        = string
  default     = "ai-inference-cluster"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ===================================================================
# 1. GCS Bucket for Model Weights
# ===================================================================
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "google_storage_bucket" "model_bucket" {
  name                        = "gemma-4-31b-weights-${random_id.bucket_suffix.hex}"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = false
}

# ===================================================================
# 2. GKE Cluster Definition (Standard Mode for strict GPU control)
# ===================================================================
resource "google_container_cluster" "primary" {
  name     = var.cluster_name
  location = var.region

  # We can't create a cluster with no node pool defined, but we want to only use
  # separately managed node pools. So we create the smallest possible default
  # node pool and immediately delete it.
  remove_default_node_pool = true
  initial_node_count       = 1

  # Enable Workload Identity (Required for GCS FUSE)
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Enable GCS FUSE CSI Driver
  addons_config {
    gcs_fuse_csi_driver_config {
      enabled = true
    }
  }

  # Enable Gateway API (Required for Inference Gateway)
  gateway_api_config {
    channel = "CHANNEL_STANDARD"
  }

  # Optional: Enable Google Managed Prometheus for metrics
  monitoring_config {
    managed_prometheus {
      enabled = true
    }
  }
}

# ===================================================================
# 3. GPU Node Pool (g2-standard-48 / 4x L4 GPUs)
# ===================================================================
resource "google_container_node_pool" "gpu_pool" {
  name       = "g2-gpu-pool"
  location   = var.region
  cluster    = google_container_cluster.primary.name
  
  # Autoscaling configuration based on your needs (1 to 3 nodes)
  autoscaling {
    min_node_count = 1
    max_node_count = 3
  }

  node_config {
    machine_type = "g2-standard-48"
    
    # Enable 4x L4 GPUs
    guest_accelerator {
      type  = "nvidia-l4"
      count = 4
      
      gpu_driver_installation_config {
        gpu_driver_version = "LATEST"
      }
    }

    # Ensure workload identity is enabled on the node
    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    # Standard GPU node taints so normal workloads don't schedule here
    taint {
      key    = "nvidia.com/gpu"
      value  = "present"
      effect = "NO_SCHEDULE"
    }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }
}

# ===================================================================
# 4. Workload Identity & IAM for GCS FUSE
# ===================================================================
# Create GCP Service Account
resource "google_service_account" "gcs_fuse_sa" {
  account_id   = "gke-vllm-gcs-fuse"
  display_name = "GKE vLLM GCS FUSE Service Account"
}

# Grant GCS Reader role to the GCP SA
resource "google_project_iam_member" "gcs_reader" {
  project = var.project_id
  role    = "roles/storage.objectViewer"
  member  = "serviceAccount:${google_service_account.gcs_fuse_sa.email}"
}

# Bind Kubernetes ServiceAccount to GCP ServiceAccount
resource "google_service_account_iam_binding" "workload_identity_binding" {
  service_account_id = google_service_account.gcs_fuse_sa.name
  role               = "roles/iam.workloadIdentityUser"

  # Note: The K8s namespace is "default" and K8s SA name is "vllm-sa"
  members = [
    "serviceAccount:${var.project_id}.svc.id.goog[default/vllm-sa]"
  ]
}

# ===================================================================
# Outputs
# ===================================================================
output "model_bucket_name" {
  value = google_storage_bucket.model_bucket.name
}

output "gcp_service_account_email" {
  value = google_service_account.gcs_fuse_sa.email
}
