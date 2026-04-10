variable "project_id" {
  description = "The GCP Project ID"
  type        = string
}

variable "service_account_id" {
  description = "The ID for the GCP service account"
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
