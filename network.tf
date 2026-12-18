resource "google_compute_network" "zt_vpc" {
  name                    = "${local.name_prefix}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false

  depends_on = [google_project_service.enabled_apis["compute.googleapis.com"]]
}

resource "google_compute_subnetwork" "scanner_subnet" {
  name                     = "${local.name_prefix}-scanner-sub"
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.zt_vpc.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true
}

resource "google_vpc_access_connector" "scanner_connector" {
  name          = "${local.short_prefix}-conn"
  project       = var.project_id
  region        = var.region
  subnet {
    name       = google_compute_subnetwork.scanner_subnet.name
    project_id = var.project_id
  }
  ip_cidr_range = var.connector_ip_cidr

  depends_on = [google_project_service.enabled_apis["vpcaccess.googleapis.com"]]
}
