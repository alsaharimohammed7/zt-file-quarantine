terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = ">= 5.0.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

# مثال اختياري: منح حساب خدمة معيّن صلاحية كتابة سجلات Cloud Logging
# عدّل member حسب حساب الخدمة الفعلي لديك في المشروع إذا احتجته من Terraform:
# resource "google_project_iam_member" "log_writer" {
#   project = var.project_id
#   role    = "roles/logging.logWriter"
#   member  = "serviceAccount:${var.scanner_service_account_email}"
# }
