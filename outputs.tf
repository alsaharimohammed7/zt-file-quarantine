output "quarantine_bucket" {
  value = google_storage_bucket.quarantine.name
}

output "clean_bucket" {
  value = google_storage_bucket.clean.name
}

output "forensics_bucket" {
  value = google_storage_bucket.forensics.name
}

output "cloud_run_service" {
  value = google_cloud_run_v2_service.file_scanner.name
}

output "eventarc_trigger" {
  value = google_eventarc_trigger.quarantine_upload_trigger.name
}

output "custom_role_id" {
  value = google_project_iam_custom_role.quarantine_processor_role.role_id
}
