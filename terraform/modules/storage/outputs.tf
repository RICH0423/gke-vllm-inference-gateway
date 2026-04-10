output "bucket_name" {
  description = "The name of the GCS bucket for model weights"
  value       = google_storage_bucket.model_bucket.name
}
