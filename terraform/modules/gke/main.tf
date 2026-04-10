# ===================================================================
# GKE Module — Cluster & GPU Node Pool
# ===================================================================

# GKE Cluster (Standard Mode for strict GPU control)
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

  # Enable Google Managed Prometheus for metrics
  monitoring_config {
    managed_prometheus {
      enabled = true
    }
  }
}

# GPU Node Pool (g2-standard-48 / 4x L4 GPUs)
resource "google_container_node_pool" "gpu_pool" {
  name     = "g2-gpu-pool"
  location = var.region
  cluster  = google_container_cluster.primary.name

  # Autoscaling configuration (1 to 3 nodes)
  autoscaling {
    min_node_count = var.gpu_pool_min_nodes
    max_node_count = var.gpu_pool_max_nodes
  }

  node_config {
    machine_type = var.gpu_machine_type

    # Enable 4x L4 GPUs
    guest_accelerator {
      type  = "nvidia-l4"
      count = var.gpu_count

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
