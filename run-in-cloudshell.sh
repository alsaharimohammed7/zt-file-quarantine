#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# تشغيل بنية Zero-Trust لفحص وعزل الملفات عبر Terraform من Cloud Shell
# يلتقط المشروع النشط تلقائياً ويعزل الحالة ويدعم معرّفاً فريداً RUN_ID
# لتفادي أي بقايا قديمة (مثل أدوار محذوفة أو مفاتيح KMS مجدولة للإتلاف).
# ---------------------------------------------------------------------------

REPO_DIR="${REPO_DIR:-$HOME/zt-file-quarantine}"
GIT_BRANCH="${GIT_BRANCH:-main}"
REGION="${REGION:-us-central1}"
ENV_NAME="${ENV_NAME:-dev}"
IMAGE_REPO_NAME="${IMAGE_REPO_NAME:-zt-quarantine-dev-scanners}"
IMAGE_NAME="${IMAGE_NAME:-file-scanner}"
AUTO_APPLY="${AUTO_APPLY:-true}"

# إذا لم يُمرّر RUN_ID يدوياً، نولّد معرّفاً قصيراً فريداً لتفادي بقايا الموارد القديمة
# إذا أردت تثبيت نفس الأسماء عبر تشغيلات متعددة، مرر RUN_ID ثابتاً مثل RUN_ID=v1
RUN_ID="${RUN_ID:-$(date +%Y%m%d%H%M%S | sha256sum | cut -c1-6)}"

PROJECT_ID="${PROJECT_ID:-${1:-$(gcloud config get-value project 2>/dev/null || true)}}"
if [[ -z "$PROJECT_ID" ]]; then
  echo "خطأ: لا يوجد مشروع GCP نشط. اختر مشروعاً عبر: gcloud config set project <PROJECT_ID>"
  exit 1
fi

gcloud config set project "$PROJECT_ID" >/dev/null

echo "=== 1. Project & Run Context ==="
echo "Project : $PROJECT_ID"
echo "Region  : $REGION"
echo "Env     : $ENV_NAME"
echo "Run ID  : $RUN_ID"

cd "$REPO_DIR"

echo "=== 2. Syncing Git repository ($GIT_BRANCH) ==="
git fetch origin "$GIT_BRANCH"
git checkout "$GIT_BRANCH"
git pull --ff-only origin "$GIT_BRANCH"

echo "=== 3. Enabling required GCP APIs ==="
gcloud services enable \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  cloudkms.googleapis.com \
  compute.googleapis.com \
  eventarc.googleapis.com \
  iam.googleapis.com \
  pubsub.googleapis.com \
  run.googleapis.com \
  storage.googleapis.com \
  vpcaccess.googleapis.com \
  --project="$PROJECT_ID"

STATE_BUCKET="zt-tfstate-${PROJECT_ID}"
STATE_PREFIX="environments/${ENV_NAME}-${RUN_ID}"

echo "=== 4. Ensuring Terraform state bucket & Artifact Registry ==="
if ! gcloud storage buckets describe "gs://${STATE_BUCKET}" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --project="$PROJECT_ID" \
    --location="$REGION" \
    --uniform-bucket-level-access
  gcloud storage buckets update "gs://${STATE_BUCKET}" \
    --project="$PROJECT_ID" \
    --versioning
fi

if ! gcloud artifacts repositories describe "$IMAGE_REPO_NAME" \
  --location="$REGION" \
  --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud artifacts repositories create "$IMAGE_REPO_NAME" \
    --repository-format=docker \
    --location="$REGION" \
    --project="$PROJECT_ID" \
    --description="Zero-Trust scanner container images"
fi

IMAGE_URI="${REGION}-docker.pkg.dev/${PROJECT_ID}/${IMAGE_REPO_NAME}/${IMAGE_NAME}:latest"

echo "=== 5. Building and pushing scanner image ==="
gcloud builds submit "$REPO_DIR/scanner-app" \
  --tag="$IMAGE_URI" \
  --project="$PROJECT_ID"

echo "=== 6. Configuring GCS backend & running Terraform ==="
cat > "$REPO_DIR/backend.tf" <<EOF
terraform {
  backend "gcs" {}
}
EOF

# نسخ احتياطي لأي حالة محلية قديمة قبل التهيئة
if [[ -f "$REPO_DIR/terraform.tfstate" ]]; then
  cp "$REPO_DIR/terraform.tfstate" "$HOME/terraform.tfstate.local-backup-$(date +%s)"
fi

export TF_VAR_project_id="$PROJECT_ID"
export TF_VAR_region="$REGION"
export TF_VAR_environment="$ENV_NAME"
export TF_VAR_run_id="$RUN_ID"

terraform init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" \
  -backend-config="prefix=${STATE_PREFIX}"

terraform validate

terraform plan \
  -var="project_id=${PROJECT_ID}" \
  -var="region=${REGION}" \
  -var="environment=${ENV_NAME}" \
  -var="run_id=${RUN_ID}" \
  -out="$REPO_DIR/tfplan"

if [[ "$AUTO_APPLY" == "true" ]]; then
  terraform apply -auto-approve "$REPO_DIR/tfplan"
  echo "=== Done: Zero-Trust infrastructure applied cleanly on $PROJECT_ID (run_id=$RUN_ID) ==="
else
  echo "=== Plan saved to $REPO_DIR/tfplan (AUTO_APPLY=$AUTO_APPLY) ==="
fi
