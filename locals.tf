locals {
  name_prefix = "${var.name_prefix}-${var.environment}"

  common_labels = {
    project     = "zt-file-quarantine"
    environment = var.environment
    managed_by  = "terraform"
    security    = "zero-trust"
  }
}