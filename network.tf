resource "google_compute_network" "zt_vpc" {
  name                    = "${local.name_prefix}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false

  depends_on = [google_project_service.enabled_apis]
}

resource "google_compute_subnetwork" "scanner_subnet" {
  name                     = "${local.name_prefix}-scanner-sub"
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.zt_vpc.id
  ip_cidr_range            = "10.20.0.0/24"
  private_ip_google_access = true
}

resource "google_vpc_access_connector" "scanner_connector" {
  name          = "${local.name_prefix}-vpc-conn"
  project       = var.project_id
  region        = var.region
  ip_cidr_range = "10.20.1.0/28"
  network       = google_compute_network.zt_vpc.name
  min_instances = 2
  max_instances = 3

  depends_on = [google_project_service.enabled_apis]
}