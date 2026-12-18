variable "project_id" {
  description = "معرّف مشروع Google Cloud المستهدف"
  type        = string
}

variable "region" {
  description = "منطقة نشر الموارد في Google Cloud"
  type        = string
  default     = "us-central1"
}

variable "environment" {
  description = "اسم البيئة (مثل dev أو staging أو prod)"
  type        = string
  default     = "dev"
}

variable "run_id" {
  description = "معرّف فريد قصير لمنع التصادم مع أدوار محذوفة أو مفاتيح KMS مجدولة للإتلاف سابقاً"
  type        = string
  default     = ""
}

variable "scanner_image" {
  description = "المسار الكامل لصورة حاوية الفاحص في Artifact Registry"
  type        = string
}

variable "subnet_cidr" {
  description = "نطاق IP الفرعي الخاص بموصل VPC"
  type        = string
  default     = "10.10.0.0/28"
}

variable "connector_ip_cidr" {
  description = "نطاق IP الخاص بـ Serverless VPC Access Connector"
  type        = string
  default     = "10.10.1.0/28"
}
