locals {
  effective_suffix = var.run_id != "" ? "-${var.run_id}" : ""
  role_suffix      = var.run_id != "" ? "_${replace(var.run_id, "-", "_")}" : ""

  name_prefix  = "zt-quarantine-${var.environment}${local.effective_suffix}"
  short_prefix = "zt-q-${var.environment}${local.effective_suffix}"

  bucket_suffix = substr(
    sha256("${var.project_id}-${var.environment}-${var.run_id}"),
    0,
    10
  )

  custom_role_id = "zt_quarantine_${var.environment}_quarantine_processor${local.role_suffix}"

  scanner_destination_role_id = "zt_${var.environment}_scanner_destination_writer${local.role_suffix}"

  scanner_sa_id  = "${local.short_prefix}-scanner-sa"
  eventarc_sa_id = "${local.short_prefix}-eventarc-sa"

  # Keep connector name short enough for Google Cloud requirements.
  vpc_connector_id = "ztc-${var.environment}-${substr(sha256(var.project_id), 0, 6)}"

  common_labels = {
    project     = "zt-file-quarantine"
    environment = var.environment
    managed_by  = "terraform"
    security    = "zero-trust"
    run_id      = var.run_id != "" ? var.run_id : "default"
  }
}
