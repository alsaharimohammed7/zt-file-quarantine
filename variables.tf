variable "project_id" {
  description = "معرف مشروع Google Cloud"
  type        = string
}

variable "region" {
  description = "المنطقة الجغرافية للموارد (مثل me-central2 أو europe-west1)"
  type        = string
  default     = "me-central2"
}

variable "environment" {
  description = "اسم البيئة (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "يجب أن تكون البيئة إحدى القيم: dev أو staging أو prod."
  }
}

variable "name_prefix" {
  description = "البادئة الأساسية لتسمية الموارد"
  type        = string
  default     = "zt-quarantine"
}

variable "scanner_image" {
  description = "مسار صورة حاوية محرك الفحص في Artifact Registry"
  type        = string
}

variable "forensics_retention_days" {
  description = "مدة الاحتفاظ بالملفات المشبوهة في حاوية الأدلة الجنائية بالأيام"
  type        = number
  default     = 90
}

variable "quarantine_ttl_days" {
  description = "مدة حذف الملفات العالقة في الحجر الصحي تلقائياً بالأيام"
  type        = number
  default     = 7
}