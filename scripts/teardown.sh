#!/usr/bin/env bash
# teardown.sh — safe teardown in correct order
#
# ORDER MATTERS. Deleting the cluster before KCC-managed resources will
# orphan real GCP resources (Pub/Sub topics, APIs, etc.) that won't be
# cleaned up automatically.
#
# Run from repo root: ./scripts/teardown.sh

set -euo pipefail

PROJECT_ID="${PROJECT_ID:-}"
REGION="${REGION:-us-central1}"
CLUSTER="${CLUSTER:-kcc-poc-cluster}"

if [[ -z "$PROJECT_ID" ]]; then
  echo "ERROR: Set PROJECT_ID env var"
  exit 1
fi

echo "==> Teardown order: KCC resources → contexts → connector → operator → IAM/GKE"
echo ""
read -rp "Proceed? (yes/no): " CONFIRM
[[ "$CONFIRM" == "yes" ]] || { echo "Aborted."; exit 1; }

# Ensure kubeconfig is current
gcloud container clusters get-credentials "$CLUSTER" \
  --region "$REGION" --project "$PROJECT_ID" 2>/dev/null || true

# ── Step 1: Delete KCC-managed GCP resources ─────────────────────────────────
echo ""
echo "==> [1/6] Deleting KCC-managed resources..."
kubectl delete -f manifests/resources/pubsub-test.yaml --ignore-not-found=true

echo "    Waiting for KCC to deprovision GCP resources (up to 3m)..."
kubectl wait pubsubtopic/kcc-test-topic -n team-alpha \
  --for=delete --timeout=3m 2>/dev/null || true

# ── Step 2: Delete ConfigConnectorContexts ───────────────────────────────────
echo ""
echo "==> [2/6] Deleting ConfigConnectorContext objects..."
for ns in team-alpha team-beta; do
  kubectl delete configconnectorcontext \
    configconnectorcontext.core.cnrm.cloud.google.com \
    -n "$ns" --ignore-not-found=true
done

# ── Step 3: Delete namespaces ─────────────────────────────────────────────────
echo ""
echo "==> [3/6] Deleting namespaces..."
kubectl delete namespace team-alpha team-beta --ignore-not-found=true

# ── Step 4: Remove ConfigConnector object ────────────────────────────────────
echo ""
echo "==> [4/6] Removing ConfigConnector..."
kubectl delete configconnector \
  configconnector.core.cnrm.cloud.google.com --ignore-not-found=true

# ── Step 5: Uninstall KCC operator ───────────────────────────────────────────
echo ""
echo "==> [5/6] Uninstalling KCC operator..."
if [[ -f operator-system/configconnector-operator.yaml ]]; then
  kubectl delete -f operator-system/configconnector-operator.yaml \
    --ignore-not-found=true
fi

# ── Step 6: Terraform destroy (IAM bindings, GSAs, GKE cluster) ──────────────
echo ""
echo "==> [6/6] Running terraform destroy..."
cd terraform/environments/poc
terraform destroy -auto-approve \
  -var="project_id=$PROJECT_ID" \
  -var="region=$REGION" \
  -var="cluster_name=$CLUSTER"
cd ../../..

echo ""
echo "==> Teardown complete."
echo "    Verify no orphaned resources:"
echo "    gcloud pubsub topics list --project=$PROJECT_ID"
echo "    gcloud iam service-accounts list --project=$PROJECT_ID"
