resource "google_project_iam_custom_role" "quarantine_processor_role" {
  role_id     = local.custom_role_id
  project     = var.project_id
  title       = "Zero-Trust Quarantine Processor (${local.name_prefix})"
  description = "صلاحيات قراءة وحذف الملفات من حاوية العزل فقط"
  permissions = [
    "storage.objects.get",
    "storage.objects.delete",
  ]

resource "google_project_iam_custom_role" "scanner_destination_writer_role" {
  role_id     = local.scanner_destination_role_id
  project     = var.project_id

  title       = "Zero Trust Scanner Destination Writer"
  description = "Allows scanner to create objects and update object metadata"

  permissions = [
    "storage.objects.create",
    "storage.objects.update"
  ]

  depends_on = [
    google_project_service.enabled_apis["iam.googleapis.com"]
  ]
}

  depends_on = [google_project_service.enabled_apis["iam.googleapis.com"]]
}

resource "google_service_account" "scanner_sa" {
  account_id   = local.scanner_sa_id
  project      = var.project_id
  display_name = "Zero-Trust Scanner SA (${local.name_prefix})"

  depends_on = [google_project_service.enabled_apis["iam.googleapis.com"]]
}

resource "google_service_account" "eventarc_sa" {
  account_id   = local.eventarc_sa_id
  project      = var.project_id
  display_name = "Zero-Trust Eventarc SA (${local.name_prefix})"

  depends_on = [google_project_service.enabled_apis["iam.googleapis.com"]]
}

resource "google_project_iam_member" "gcs_pubsub_publisher" {
  project = var.project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}

resource "google_project_iam_member" "eventarc_receiver" {
  project = var.project_id
  role    = "roles/eventarc.eventReceiver"
  member  = "serviceAccount:${google_service_account.eventarc_sa.email}"
}

resource "google_project_iam_member" "eventarc_run_invoker" {
  project = var.project_id
  role    = "roles/run.invoker"
  member  = "serviceAccount:${google_service_account.eventarc_sa.email}"
}

resource "google_storage_bucket_iam_member" "scanner_quarantine_processor" {
  bucket = google_storage_bucket.quarantine.name
  role   = google_project_iam_custom_role.quarantine_processor_role.id
  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

resource "google_storage_bucket_iam_member" "scanner_clean_creator" {
  bucket = google_storage_bucket.clean.name

  role = google_project_iam_custom_role.scanner_destination_writer_role.id

  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

resource "google_storage_bucket_iam_member" "scanner_forensics_creator" {
  bucket = google_storage_bucket.forensics.name

  role = google_project_iam_custom_role.scanner_destination_writer_role.id

  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

resource "google_kms_crypto_key_iam_member" "clean_bucket_kms_encrypter" {
  crypto_key_id = google_kms_crypto_key.clean_bucket_key.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}

resource "google_kms_crypto_key_iam_member" "forensics_bucket_kms_encrypter" {
  crypto_key_id = google_kms_crypto_key.forensics_bucket_key.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}
