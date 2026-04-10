output "service_account_email" {
  description = "The email of the GCP service account for GCS FUSE"
  value       = google_service_account.gcs_fuse_sa.email
}
