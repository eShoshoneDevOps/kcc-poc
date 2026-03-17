#!/usr/bin/env bash
# scripts/test-isolation.sh
#
# Verifies that namespace isolation is working correctly in namespaced mode:
#   - team-alpha can see its own resources
#   - team-beta can see its own resources
#   - Neither namespace's resources are visible from the other
#
# Run AFTER apply.sh has completed and resources are Ready=True.

set -euo pipefail

PASS=0
FAIL=0

check() {
  local desc="$1"
  local expected="$2"   # "found" or "empty"
  local actual="$3"

  if [[ "$expected" == "found" && -n "$actual" ]]; then
    echo "  PASS  $desc"
    ((PASS++))
  elif [[ "$expected" == "empty" && -z "$actual" ]]; then
    echo "  PASS  $desc"
    ((PASS++))
  else
    echo "  FAIL  $desc"
    echo "        expected: $expected"
    echo "        got:      '${actual:-<empty>}'"
    ((FAIL++))
  fi
}

echo ""
echo "==> Namespace isolation tests"
echo ""

# ── team-alpha ────────────────────────────────────────────────────────────────
echo "-- team-alpha --"

ALPHA_TOPIC=$(kubectl get pubsubtopic kcc-test-topic -n team-alpha \
  --ignore-not-found -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check "team-alpha can see its own PubSubTopic" "found" "$ALPHA_TOPIC"

ALPHA_SEES_BETA_BUCKET=$(kubectl get storagebucket kcc-test-bucket-team-beta \
  -n team-alpha --ignore-not-found -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check "team-alpha cannot see team-beta StorageBucket" "empty" "$ALPHA_SEES_BETA_BUCKET"

echo ""
echo "-- team-beta --"

BETA_BUCKET=$(kubectl get storagebucket kcc-test-bucket-team-beta -n team-beta \
  --ignore-not-found -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check "team-beta can see its own StorageBucket" "found" "$BETA_BUCKET"

BETA_SEES_ALPHA_TOPIC=$(kubectl get pubsubtopic kcc-test-topic \
  -n team-beta --ignore-not-found -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check "team-beta cannot see team-alpha PubSubTopic" "empty" "$BETA_SEES_ALPHA_TOPIC"

echo ""
echo "-- controller pods --"

CNRM_PODS=$(kubectl get pods -n cnrm-system \
  --field-selector=status.phase=Running -o jsonpath='{.items[*].metadata.name}' 2>/dev/null || true)
check "cnrm-system has running pods" "found" "$CNRM_PODS"

# Check per-namespace controller pods exist
for NS in team-alpha team-beta; do
  CTL_POD=$(kubectl get pods -n cnrm-system \
    -l "cnrm.cloud.google.com/component=cnrm-controller-manager,cnrm.cloud.google.com/scoped-namespace=$NS" \
    --field-selector=status.phase=Running \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
  check "cnrm-system has running controller for $NS" "found" "$CTL_POD"
done

echo ""
echo "==> Results: ${PASS} passed, ${FAIL} failed"
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
