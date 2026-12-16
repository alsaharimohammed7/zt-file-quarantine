# حساب خدمة محرك الفحص على Cloud Run
resource "google_service_account" "scanner_sa" {
  account_id   = "${var.name_prefix}-scan-${var.environment}"
  display_name = "Zero-Trust File Scanner Service Account (${var.environment})"
}

# حساب خدمة مشغل Eventarc
resource "google_service_account" "eventarc_sa" {
  account_id   = "${var.name_prefix}-evnt-${var.environment}"
  display_name = "Eventarc Trigger Service Account (${var.environment})"
}

# دور مخصص بأقل الصلاحيات (قراءة وحذف الكائنات فقط من الحجر الصحي)
resource "google_project_iam_custom_role" "quarantine_processor_role" {
  role_id     = replace("${local.name_prefix}_quarantine_processor", "-", "_")
  title       = "Zero-Trust Quarantine Processor (${var.environment})"
  description = "يسمح بقراءة وحذف الكائنات من حاوية الحجر الصحي فقط بعد فحصها"
  permissions = [
    "storage.objects.get",
    "storage.objects.delete"
  ]
}

resource "google_storage_bucket_iam_member" "scanner_quarantine_processor" {
  bucket = google_storage_bucket.quarantine.name
  role   = google_project_iam_custom_role.quarantine_processor_role.id
  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

# الكتابة فقط في حاوية الملفات النظيفة (بدون صلاحية الحذف أو القراءة)
resource "google_storage_bucket_iam_member" "scanner_clean_creator" {
  bucket = google_storage_bucket.clean.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

# الكتابة فقط في حاوية الأدلة الجنائية (بدون صلاحية الحذف أو التعديل)
resource "google_storage_bucket_iam_member" "scanner_forensics_creator" {
  bucket = google_storage_bucket.forensics.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.scanner_sa.email}"
}

# السماح لخدمة Cloud Storage باستخدام مفاتيح KMS للتشفير
data "google_storage_project_service_account" "gcs_account" {
  project    = var.project_id
  depends_on = [google_project_service.enabled_apis]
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

# صلاحيات Eventarc لاستقبال أحداث التخزين واستدعاء Cloud Run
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

# السماح لـ Cloud Storage بنشر أحداث Pub/Sub لـ Eventarc
resource "google_project_iam_member" "gcs_pubsub_publisher" {
  project = var.project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}