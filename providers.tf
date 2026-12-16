terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # يُنصح بإنشاء حاوية GCS مخصصة وتفعيل Versioning عليها ثم فك التعليق
  # backend "gcs" {
  #   bucket = "YOUR-TFSTATE-BUCKET-NAME"
  #   prefix = "zt-file-quarantine/dev"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region
}