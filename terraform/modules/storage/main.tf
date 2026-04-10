# ===================================================================
# Storage Module — GCS Bucket for Model Weights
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
