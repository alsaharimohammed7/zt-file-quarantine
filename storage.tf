resource "google_storage_bucket" "quarantine" {
  name = "zt-${var.environment}-${local.bucket_suffix}-quarantine"

  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  labels = local.common_labels

  depends_on = [
    google_project_service.enabled_apis["storage.googleapis.com"]
  ]
}

resource "google_storage_bucket" "clean" {
  name = "${local.name_prefix}-clean-${var.project_id}"

  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  labels = local.common_labels

  encryption {
    default_kms_key_name = google_kms_crypto_key.clean_bucket_key.id
  }

  depends_on = [
    google_kms_crypto_key_iam_member.clean_bucket_kms_encrypter
  ]
}

resource "google_storage_bucket" "forensics" {
  name = "zt-${var.environment}-${local.bucket_suffix}-forensics"

  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  labels = local.common_labels

  encryption {
    default_kms_key_name = google_kms_crypto_key.forensics_bucket_key.id
  }

  depends_on = [
    google_kms_crypto_key_iam_member.forensics_bucket_kms_encrypter
  ]
}
