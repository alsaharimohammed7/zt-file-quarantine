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
GRANT_BUILD_LOGS_WRITER="${GRANT_BUILD_LOGS_WRITER:-false}"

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

if [ "$GRANT_BUILD_LOGS_WRITER" = "true" ]; then
  PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)" 2>/dev/null || true)"
  if [ -n "$PROJECT_NUMBER" ]; then
    COMPUTE_SA="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member="serviceAccount:${COMPUTE_SA}" \
      --role="roles/logging.logWriter" \
      --quiet >/dev/null 2>&1 || echo "Note: Could not bind roles/logging.logWriter automatically; continuing."
  fi
fi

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

echo "=== 5. Ensuring Terraform & GCS backend block, then running Terraform ==="
if ! terraform version >/dev/null 2>&1; then
  echo "Real Terraform binary not found or not runnable. Installing via HashiCorp apt repository..."
  wget -qO - https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(grep -oP '(?<=UBUNTU_CODENAME=).*' /etc/os-release || lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
  sudo apt-get update -qq && sudo apt-get install -y -qq terraform
fi
terraform version

if ! grep -rnE '^[[:space:]]*[^#]*backend[[:space:]]*"gcs"' *.tf 2>/dev/null; then
  printf 'terraform {\n  backend "gcs" {}\n}\n' > backend.tf
fi

terraform init -input=false -migrate-state -force-copy \
  -backend-config="bucket=${STATE_BUCKET}" \
  -backend-config="prefix=environments/${ENV_NAME}"

terraform validate
terraform plan -input=false -out=tfplan

if [ "$AUTO_APPLY" = "true" ]; then
  terraform apply -input=false tfplan
  rm -f tfplan
  echo "=== Done: Infrastructure built and applied cleanly ==="
else
  echo "=== Plan completed (set AUTO_APPLY=true to apply automatically) ==="
fi
