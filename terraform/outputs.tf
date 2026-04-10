output "model_bucket_name" {
  description = "The name of the GCS bucket for model weights"
  value       = module.storage.bucket_name
}

output "gcp_service_account_email" {
  description = "The email of the GCP service account for GCS FUSE"
  value       = module.iam.service_account_email
}

output "cluster_name" {
  description = "The name of the GKE cluster"
  value       = module.gke.cluster_name
}

output "cluster_connection_command" {
  description = "gcloud command to connect to the GKE cluster"
  value       = "gcloud container clusters get-credentials ${module.gke.cluster_name} --region ${module.gke.cluster_location} --project ${var.project_id}"
}
