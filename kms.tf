resource "google_kms_key_ring" "quarantine_ring" {
  name     = "${local.name_prefix}-kr"
  location = var.region
  project  = var.project_id

  depends_on = [google_project_service.enabled_apis]
}

resource "google_kms_crypto_key" "clean_bucket_key" {
  name            = "${local.name_prefix}-clean-key"
  key_ring        = google_kms_key_ring.quarantine_ring.id
  rotation_period = "7776000s" # تدوير المفتاح كل 90 يوماً

  labels = local.common_labels

  lifecycle {
    prevent_destroy = false # يُنصح بتغييرها إلى true في بيئة الإنتاج (prod)
  }
}

resource "google_kms_crypto_key" "forensics_bucket_key" {
  name            = "${local.name_prefix}-forensics-key"
  key_ring        = google_kms_key_ring.quarantine_ring.id
  rotation_period = "7776000s"

  labels = local.common_labels

  lifecycle {
    prevent_destroy = false
  }
}