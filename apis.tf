locals {
  required_apis = toset([
    "run.googleapis.com",
    "eventarc.googleapis.com",
    "cloudkms.googleapis.com",
    "vpcaccess.googleapis.com",
    "storage.googleapis.com",
    "artifactregistry.googleapis.com",
    "pubsub.googleapis.com"
  ])
}

resource "google_project_service" "enabled_apis" {
  for_each           = local.required_apis
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}