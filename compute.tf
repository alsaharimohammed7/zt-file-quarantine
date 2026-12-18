resource "google_cloud_run_v2_service" "file_scanner" {
  name                = "${local.name_prefix}-scanner"
  project             = var.project_id
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_INTERNAL_ONLY"
  deletion_protection = false
  labels              = local.common_labels

  template {
    service_account = google_service_account.scanner_sa.email

    vpc_access {
      connector = google_vpc_access_connector.scanner_connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    containers {
      image = var.scanner_image

      env {
        name  = "QUARANTINE_BUCKET"
        value = google_storage_bucket.quarantine.name
      }

      env {
        name  = "CLEAN_BUCKET"
        value = google_storage_bucket.clean.name
      }

      env {
        name  = "FORENSICS_BUCKET"
        value = google_storage_bucket.forensics.name
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "1Gi"
        }
      }
    }
  }

  depends_on = [
    google_project_service.enabled_apis["run.googleapis.com"],
    google_artifact_registry_repository_iam_member.scanner_reader,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "eventarc_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.file_scanner.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.eventarc_sa.email}"
}

resource "google_eventarc_trigger" "quarantine_upload_trigger" {
  name     = "${local.name_prefix}-quarantine-trigger"
  project  = var.project_id
  location = var.region
  labels   = local.common_labels

  matching_criteria {
    attribute = "type"
    value     = "google.cloud.storage.object.v1.finalized"
  }

  matching_criteria {
    attribute = "bucket"
    value     = google_storage_bucket.quarantine.name
  }

  destination {
    cloud_run_service {
      service = google_cloud_run_v2_service.file_scanner.name
      region  = var.region
    }
  }

  service_account = google_service_account.eventarc_sa.email

  depends_on = [
    google_project_service.enabled_apis["eventarc.googleapis.com"],
    google_project_iam_member.eventarc_receiver,
    google_cloud_run_v2_service_iam_member.eventarc_invoker,
    google_project_iam_member.gcs_pubsub_publisher,
  ]
}
