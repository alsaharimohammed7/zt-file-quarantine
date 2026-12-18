#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# Zero-Trust File Quarantine - Cloud Shell Runner
# ==========================================

echo "=== 1. Detecting active GCP project in Cloud Shell ==="
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-us-central1}"
ENV_NAME="${ENV_NAME:-dev}"
AUTO_APPLY="${AUTO_APPLY:-false}"
RUN_ID="${RUN_ID:-zt01a2}"

if [[ -z "${PROJECT_ID}" || "${PROJECT_ID}" == "(unset)" ]]; then
  echo "ERROR: No active GCP project detected. Run: gcloud config set project <PROJECT_ID>"
  exit 1
fi

SHORT_RUN_ID="$(printf '%s' "${RUN_ID}" | tr -cd 'a-zA-Z0-9' | tr '[:upper:]' '[:lower:]' | cut -c1-6)"
SHORT_RUN_ID="${SHORT_RUN_ID:-zt01a2}"

gcloud config set project "${PROJECT_ID}" >/dev/null
echo "Using project: ${PROJECT_ID} | region: ${REGION} | env: ${ENV_NAME} | run_id: ${SHORT_RUN_ID}"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${REPO_DIR}"

echo "=== 2. Fetching latest code from Git ==="
if [[ -d ".git" ]]; then
  git fetch origin main || true
  # لا يستخدم reset --hard حتى لا يمسح تعديلاتك المحلية بالخطأ
  git status -s || true
fi

echo "=== 3. Enabling required APIs and ensuring state bucket & Artifact Registry ==="
gcloud services enable \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  cloudkms.googleapis.com \
  cloudresourcemanager.googleapis.com \
  eventarc.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  logging.googleapis.com \
  run.googleapis.com \
  secretmanager.googleapis.com \
  storage.googleapis.com \
  vpcaccess.googleapis.com \
  --project="${PROJECT_ID}"

STATE_BUCKET="zt-tfstate-${PROJECT_ID}"
STATE_PREFIX="zt-quarantine/${ENV_NAME}/${SHORT_RUN_ID}"

if ! gcloud storage buckets describe "gs://${STATE_BUCKET}" >/dev/null 2>&1; then
  echo "Creating gs://${STATE_BUCKET}/ ..."
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --project="${PROJECT_ID}" \
    --location="${REGION}" \
    --uniform-bucket-level-access
  gcloud storage buckets update "gs://${STATE_BUCKET}" --versioning
else
  echo "State bucket gs://${STATE_BUCKET} already exists."
fi

IMAGE_REPO_NAME="zt-quarantine-${ENV_NAME}-scanners"
IMAGE_NAME="file-scanner"
IMAGE_URI="${REGION}-docker.pkg.dev/${PROJECT_ID}/${IMAGE_REPO_NAME}/${IMAGE_NAME}:latest"

if ! gcloud artifacts repositories describe "${IMAGE_REPO_NAME}" \
  --location="${REGION}" \
  --project="${PROJECT_ID}" >/dev/null 2>&1; then
  gcloud artifacts repositories create "${IMAGE_REPO_NAME}" \
    --repository-format=docker \
    --location="${REGION}" \
    --project="${PROJECT_ID}" \
    --description="Docker repository for Zero-Trust file scanner"
else
  echo "Artifact Registry repo ${IMAGE_REPO_NAME} already exists."
fi

echo "=== 4. Building and pushing scanner-app image ==="
if [[ -d "${REPO_DIR}/scanner-app" ]]; then
  gcloud builds submit "${REPO_DIR}/scanner-app" \
    --tag="${IMAGE_URI}" \
    --project="${PROJECT_ID}"
else
  echo "WARNING: scanner-app directory not found in ${REPO_DIR}. Skipping image build."
fi

echo "=== 5. Ensuring Terraform & GCS backend block, then running Terraform ==="
export PATH="$HOME/bin:$PATH"
TF_VERSION="1.9.8"
TF_BIN="$HOME/bin/terraform"

if [[ ! -x "${TF_BIN}" ]] || ! "${TF_BIN}" version >/dev/null 2>&1; then
  echo "Installing Terraform v${TF_VERSION} into \$HOME/bin ..."
  mkdir -p "$HOME/bin"
  curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip" -o /tmp/tf.zip
  unzip -o /tmp/tf.zip -d "$HOME/bin" >/dev/null
  rm -f /tmp/tf.zip
  chmod +x "${TF_BIN}"
fi

"${TF_BIN}" version

cat > "${REPO_DIR}/backend.tf" <<EOF
terraform {
  backend "gcs" {}
}
EOF

export TF_VAR_project_id="${PROJECT_ID}"
export TF_VAR_region="${REGION}"
export TF_VAR_environment="${ENV_NAME}"
export TF_VAR_run_id="${SHORT_RUN_ID}"
export TF_VAR_scanner_image="${IMAGE_URI}"

"${TF_BIN}" init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" \
  -backend-config="prefix=${STATE_PREFIX}"

"${TF_BIN}" validate

"${TF_BIN}" plan \
  -var="project_id=${PROJECT_ID}" \
  -var="region=${REGION}" \
  -var="environment=${ENV_NAME}" \
  -var="run_id=${SHORT_RUN_ID}" \
  -var="scanner_image=${IMAGE_URI}" \
  -out=tfplan

if [[ "${AUTO_APPLY}" == "true" ]]; then
  echo "=== 6. Applying Terraform plan ==="
  "${TF_BIN}" apply -auto-approve tfplan
else
  echo "=== Plan completed (set AUTO_APPLY=true to apply automatically) ==="
fi
