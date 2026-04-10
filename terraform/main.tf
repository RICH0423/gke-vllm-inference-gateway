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

provider "google" {
  project = var.project_id
  region  = var.region
}

# ===================================================================
# Modules
# ===================================================================

module "storage" {
  source = "./modules/storage"
  region = var.region
}

module "gke" {
  source = "./modules/gke"

  project_id         = var.project_id
  region             = var.region
  cluster_name       = var.cluster_name
  gpu_machine_type   = var.gpu_machine_type
  gpu_count          = var.gpu_count
  gpu_pool_min_nodes = var.gpu_pool_min_nodes
  gpu_pool_max_nodes = var.gpu_pool_max_nodes
}

module "iam" {
  source = "./modules/iam"

  project_id          = var.project_id
  service_account_id  = var.service_account_id
  k8s_namespace       = var.k8s_namespace
  k8s_service_account = var.k8s_service_account
}
