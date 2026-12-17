#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/alsaharimohammed7/zt-file-quarantine.git}"
WORK_DIR="${WORK_DIR:-$HOME/zt-file-quarantine}"
REGION="${REGION:-us-central1}"
ENV_NAME="${ENV_NAME:-dev}"
AR_REPO="${AR_REPO:-zt-quarantine-dev-scanners}"
IMAGE_NAME="${IMAGE_NAME:-file-scanner}"
APP_DIR="${APP_DIR:-scanner-app}"
AUTO_APPLY="${AUTO_APPLY:-true}"

echo "=== 1. Detecting active GCP project in Cloud Shell ==="
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
if [ -z "$PROJECT_ID" ] || [ "$PROJECT_ID" = "(unset)" ]; then
  echo "Error: No active GCP project set in Cloud Shell. Run: gcloud config set project <PROJECT_ID>"
  exit 1
fi
gcloud config set project "$PROJECT_ID" >/dev/null
echo "Using project: $PROJECT_ID | region: $REGION | env: $ENV_NAME"

echo "=== 2. Fetching latest code from Git ==="
if [ -d "$WORK_DIR/.git" ]; then
  git -C "$WORK_DIR" fetch origin main
  git -C "$WORK_DIR" reset --hard origin/main
else
  rm -rf "$WORK_DIR"
  git clone "$REPO_URL" "$WORK_DIR"
fi
cd "$WORK_DIR"

echo "=== 3. Enabling required APIs and ensuring state bucket & Artifact Registry ==="
gcloud services enable \
  storage.googleapis.com \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  run.googleapis.com \
  vpcaccess.googleapis.com \
  eventarc.googleapis.com \
  cloudkms.googleapis.com \
  pubsub.googleapis.com \
  iam.googleapis.com \
  --quiet

STATE_BUCKET="zt-tfstate-${PROJECT_ID}"
if ! gcloud storage buckets describe "gs://${STATE_BUCKET}" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --project="$PROJECT_ID" \
    --location="$REGION" \
    --uniform-bucket-level-access \
    --public-access-prevention \
    --quiet
  gcloud storage buckets update "gs://${STATE_BUCKET}" --versioning --quiet
fi

if ! gcloud artifacts repositories describe "$AR_REPO" --location="$REGION" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud artifacts repositories create "$AR_REPO" \
    --repository-format=docker \
    --location="$REGION" \
    --project="$PROJECT_ID" \
    --quiet
fi

echo "=== 4. Building and pushing scanner-app image ==="
REGISTRY_HOST="${REGION}-docker.pkg.dev"
IMAGE_BASE="${REGISTRY_HOST}/${PROJECT_ID}/${AR_REPO}/${IMAGE_NAME}"
TAG_SHA="$(git rev-parse --short=12 HEAD)"

gcloud builds submit "$APP_DIR" \
  --project="$PROJECT_ID" \
  --tag="${IMAGE_BASE}:${TAG_SHA}" \
  --tag="${IMAGE_BASE}:latest" \
  --quiet

DIGEST="$(gcloud artifacts docker images describe "${IMAGE_BASE}:${TAG_SHA}" \
  --format="value(image_summary.digest)" 2>/dev/null || true)"

if [ -n "$DIGEST" ]; then
  FINAL_IMAGE="${IMAGE_BASE}@${DIGEST}"
else
  FINAL_IMAGE="${IMAGE_BASE}:${TAG_SHA}"
fi

export TF_VAR_project_id="$PROJECT_ID"
export TF_VAR_region="$REGION"
export TF_VAR_environment="$ENV_NAME"
export TF_VAR_scanner_image="$FINAL_IMAGE"

echo "=== 5. Ensuring GCS backend block and running Terraform ==="
if ! grep -rn 'backend\s*"gcs"' *.tf 2>/dev/null; then
  printf 'terraform {\n  backend "gcs" {}\n}\n' > backend.tf
fi

terraform init -input=false -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" \
  -backend-config="prefix=environments/${ENV_NAME}"

terraform validate
terraform plan -input=false -out=tfplan

if [ "$AUTO_APPLY" = "true" ]; then
  terraform apply -input=false tfplan
  echo "=== Done: Infrastructure built and applied cleanly ==="
else
  echo "=== Plan completed (set AUTO_APPLY=true to apply automatically) ==="
fi
