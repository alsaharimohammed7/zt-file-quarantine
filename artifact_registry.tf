resource "google_artifact_registry_repository" "scanners" {
  location      = var.region
  repository_id = "${local.name_prefix}-scanners"
  description   = "مستودع صور حاويات محرك فحص الملفات"
  format        = "DOCKER"
  project       = var.project_id
  labels        = local.common_labels

  depends_on = [google_project_service.enabled_apis]
}

resource "google_artifact_registry_repository_iam_member" "scanner_reader" {
  project    = var.project_id
  location   = google_artifact_registry_repository.scanners.location
  repository = google_artifact_registry_repository.scanners.repository_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.scanner_sa.email}"
}