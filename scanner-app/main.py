import hashlib
import json
import logging
import os
import tempfile
from pathlib import Path

import functions_framework
import magic
from cloudevents.http import CloudEvent
from google.cloud import storage
from google.cloud.exceptions import NotFound

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("zt-file-scanner")

QUARANTINE_BUCKET = os.environ["QUARANTINE_BUCKET"]
CLEAN_BUCKET = os.environ["CLEAN_BUCKET"]
FORENSICS_BUCKET = os.environ["FORENSICS_BUCKET"]

# الامتدادات المسموحة والأنواع MIME المطابقة لها (يمكن تعديلها حسب متطلبات OCR/الترجمة)
ALLOWED_EXT_TO_MIME: dict[str, set[str]] = {
    ".pdf": {"application/pdf"},
    ".png": {"image/png"},
    ".jpg": {"image/jpeg"},
    ".jpeg": {"image/jpeg"},
    ".txt": {"text/plain"},
}

storage_client = storage.Client()


def compute_sha256(file_path: Path) -> str:
    digest = hashlib.sha256()
    with file_path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inspect_magic_bytes(file_path: Path) -> tuple[str, str]:
    header_bytes = file_path.read_bytes()[:4096]
    mime_type = magic.from_buffer(header_bytes, mime=True)
    description = magic.from_buffer(header_bytes)
    return mime_type, description


def is_file_clean(file_name: str, mime_type: str) -> tuple[bool, str]:
    ext = Path(file_name).suffix.lower()
    if not ext or ext not in ALLOWED_EXT_TO_MIME:
        return False, f"extension_not_allowed:{ext or 'none'}"

    expected_mimes = ALLOWED_EXT_TO_MIME[ext]
    if mime_type not in expected_mimes:
        return False, f"magic_mime_mismatch:ext={ext},detected={mime_type}"

    return True, "clean"


def route_and_cleanup(
    src_blob: storage.Blob,
    dest_bucket_name: str,
    metadata: dict[str, str],
) -> None:
    dest_bucket = storage_client.bucket(dest_bucket_name)

    dest_blob = dest_bucket.blob(src_blob.name)
    dest_blob.metadata = {
        **(src_blob.metadata or {}),
        **metadata,
    }

    storage_client.bucket(QUARANTINE_BUCKET).copy_blob(
        src_blob,
        dest_bucket,
        new_name=src_blob.name,
        destination_blob=dest_blob,
    )

    src_blob.delete()
    
@functions_framework.cloud_event
def scan_quarantined_file(cloud_event: CloudEvent) -> tuple[str, int]:
    data = cloud_event.data or {}
    bucket_name = data.get("bucket")
    file_name = data.get("name")

    if not bucket_name or not file_name:
        logger.warning("Missing bucket or file name in CloudEvent data: %s", data)
        return "Invalid event payload", 400

    # تجاهل الأحداث القادمة من حاويات أخرى أو "مجلدات" وهمية تنتهي بـ /
    if bucket_name != QUARANTINE_BUCKET or file_name.endswith("/"):
        logger.info("Skipping event for bucket=%s name=%s", bucket_name, file_name)
        return "Ignored", 200

    quarantine_bucket = storage_client.bucket(QUARANTINE_BUCKET)
    src_blob = quarantine_bucket.blob(file_name)

    # ضمان Idempotency في حال إعادة إرسال الحدث من Eventarc بعد الحذف
    if not src_blob.exists():
        logger.info("Object already processed or deleted: %s", file_name)
        return "Already processed", 200

    with tempfile.TemporaryDirectory() as tmp_dir:
        local_path = Path(tmp_dir) / Path(file_name).name
        try:
            src_blob.download_to_filename(str(local_path))
        except NotFound:
            logger.info("Object disappeared before download: %s", file_name)
            return "Not found", 200

        sha256_hash = compute_sha256(local_path)
        detected_mime, magic_desc = inspect_magic_bytes(local_path)
        passed, reason = is_file_clean(file_name, detected_mime)

    scan_metadata = {
        "sha256": sha256_hash,
        "detected_mime": detected_mime,
        "magic_description": magic_desc[:200],
        "scan_verdict": "CLEAN" if passed else "SUSPICIOUS",
        "scan_reason": reason,
    }

    target_bucket = CLEAN_BUCKET if passed else FORENSICS_BUCKET
    route_and_cleanup(src_blob, target_bucket, scan_metadata)

    logger.info(
        json.dumps(
            {
                "file": file_name,
                "sha256": sha256_hash,
                "detected_mime": detected_mime,
                "verdict": scan_metadata["scan_verdict"],
                "reason": reason,
                "destination_bucket": target_bucket,
            }
        )
    )
    return "Scanned", 200