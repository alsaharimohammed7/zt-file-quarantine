project_id               = "YOUR_ACTUAL_PROJECT_ID"
region                   = "me-central2"
environment              = "dev"
name_prefix              = "zt-quarantine"
scanner_image            = "me-central2-docker.pkg.dev/YOUR_ACTUAL_PROJECT_ID/zt-quarantine-dev-scanners/file-scanner:latest"
forensics_retention_days = 90
quarantine_ttl_days      = 7