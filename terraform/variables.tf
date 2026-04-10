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

variable "gpu_machine_type" {
  description = "Machine type for GPU node pool"
  type        = string
  default     = "g2-standard-48"
}

variable "gpu_count" {
  description = "Number of GPUs per node"
  type        = number
  default     = 4
}

variable "gpu_pool_min_nodes" {
  description = "Minimum number of nodes in the GPU node pool"
  type        = number
  default     = 1
}

variable "gpu_pool_max_nodes" {
  description = "Maximum number of nodes in the GPU node pool"
  type        = number
  default     = 3
}

variable "service_account_id" {
  description = "The ID for the GCP service account used by GCS FUSE"
  type        = string
  default     = "gke-vllm-gcs-fuse"
}

variable "k8s_namespace" {
  description = "Kubernetes namespace for the vLLM workload"
  type        = string
  default     = "default"
}

variable "k8s_service_account" {
  description = "Kubernetes ServiceAccount name for the vLLM workload"
  type        = string
  default     = "vllm-sa"
}
