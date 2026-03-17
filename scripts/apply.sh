#!/usr/bin/env bash
# apply.sh — full end-to-end apply for KCC POC
# Run from repo root: ./scripts/apply.sh

set -euo pipefail

# ── Config (edit these or export as env vars before running) ──────────────────
PROJECT_ID="${PROJECT_ID:-$(terraform -chdir=terraform/environments/poc output -raw project_id 2>/dev/null || echo "")}"
REGION="${REGION:-us-central1}"
CLUSTER="${CLUSTER:-kcc-poc-cluster}"

if [[ -z "$PROJECT_ID" ]]; then
  echo "ERROR: Set PROJECT_ID env var or configure terraform.tfvars first"
  exit 1
fi

echo "==> Project:  $PROJECT_ID"
echo "==> Region:   $REGION"
echo "==> Cluster:  $CLUSTER"
echo ""

# ── Step 1: Terraform (APIs, GKE, IAM) ───────────────────────────────────────
echo "==> [1/5] Running Terraform..."
cd terraform/environments/poc
terraform init -upgrade
terraform apply -auto-approve \
  -var="project_id=$PROJECT_ID" \
  -var="region=$REGION" \
  -var="cluster_name=$CLUSTER"
cd ../../..

# ── Step 2: Get kubeconfig ────────────────────────────────────────────────────
echo ""
echo "==> [2/5] Fetching kubeconfig..."
gcloud container clusters get-credentials "$CLUSTER" \
  --region "$REGION" --project "$PROJECT_ID"

# ── Step 3: Install KCC operator ─────────────────────────────────────────────
echo ""
echo "==> [3/5] Installing KCC operator..."
if [[ ! -f release-bundle.tar.gz ]]; then
  gsutil cp gs://configconnector-operator/latest/release-bundle.tar.gz .
fi
tar zxvf release-bundle.tar.gz --overwrite

kubectl apply -f operator-system/configconnector-operator.yaml

echo "    Waiting for KCC operator to be ready (up to 5m)..."
kubectl wait -n cnrm-system \
  --for=condition=Ready pod --all --timeout=5m

# ── Step 4: Apply ConfigConnector (namespaced mode) ──────────────────────────
echo ""
echo "==> [4/5] Applying ConfigConnector (namespaced mode)..."
kubectl apply -f manifests/config-connector/config-connector.yaml

# ── Step 5: Apply namespaces + test resources ─────────────────────────────────
echo ""
echo "==> [5/5] Applying namespaces and test resources..."

# Namespace manifests were rendered by `terraform apply` (kcc-namespaces module)
# with the correct project ID and GSA emails already substituted in.
for ns in team-alpha team-beta; do
  kubectl apply -f "manifests/namespaces/${ns}.yaml"
done

# Wait briefly for ConfigConnectorContext to be processed
sleep 10

kubectl apply -f manifests/resources/pubsub-test.yaml

echo ""
echo "==> Done! Watching PubSubTopic reconciliation..."
kubectl get pubsubtopic kcc-test-topic -n team-alpha -w &
WATCH_PID=$!
sleep 30
kill $WATCH_PID 2>/dev/null || true

echo ""
echo "==> Validation commands:"
echo "    kubectl get pods -n cnrm-system"
echo "    kubectl describe pubsubtopic kcc-test-topic -n team-alpha"
echo "    gcloud pubsub topics list --project=$PROJECT_ID"
