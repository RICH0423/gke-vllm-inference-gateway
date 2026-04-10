variable "project_id" {
  description = "The GCP Project ID"
  type        = string
}

variable "region" {
  description = "GCP Region"
  type        = string
}

variable "cluster_name" {
  description = "GKE Cluster Name"
  type        = string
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
