output "quarantine_bucket_name" {
  description = "اسم حاوية الحجر الصحي للملفات الواردة"
  value       = google_storage_bucket.quarantine.name
}

output "clean_bucket_name" {
  description = "اسم حاوية الملفات النظيفة المشفرة بـ CMEK"
  value       = google_storage_bucket.clean.name
}

output "forensics_bucket_name" {
  description = "اسم حاوية الأدلة الجنائية للملفات المشبوهة المشفرة بـ CMEK"
  value       = google_storage_bucket.forensics.name
}

output "clean_kms_key_id" {
  description = "معرف مفتاح التشفير CMEK لحاوية الملفات النظيفة"
  value       = google_kms_crypto_key.clean_bucket_key.id
}

output "forensics_kms_key_id" {
  description = "معرف مفتاح التشفير CMEK لحاوية الأدلة الجنائية"
  value       = google_kms_crypto_key.forensics_bucket_key.id
}

output "scanner_service_name" {
  description = "اسم خدمة Cloud Run الخاصة بمحرك الفحص"
  value       = google_cloud_run_v2_service.file_scanner.name
}

output "scanner_service_url" {
  description = "رابط خدمة Cloud Run (مقيد بالوصول الداخلي فقط)"
  value       = google_cloud_run_v2_service.file_scanner.uri
}

output "vpc_network_name" {
  description = "اسم شبكة VPC المعزولة"
  value       = google_compute_network.zt_vpc.name
}