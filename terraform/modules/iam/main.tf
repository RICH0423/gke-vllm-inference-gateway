# ===================================================================
# IAM Module — Workload Identity & GCS FUSE Permissions
# ===================================================================

# Create GCP Service Account
resource "google_service_account" "gcs_fuse_sa" {
  account_id   = var.service_account_id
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

  members = [
    "serviceAccount:${var.project_id}.svc.id.goog[${var.k8s_namespace}/${var.k8s_service_account}]"
  ]
}
