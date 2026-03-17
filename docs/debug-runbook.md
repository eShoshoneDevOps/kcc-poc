# KCC POC — debug runbook

Common failure modes and how to diagnose them.

---

## 1. KCC resource stuck at `Ready=False` or `Ready=Unknown`

### Get the error reason

```bash
kubectl describe pubsubtopic kcc-test-topic -n team-alpha
# Look for: Conditions → Ready → Message
```

```bash
# Tail the controller logs for this namespace
kubectl logs -n cnrm-system \
  -l cnrm.cloud.google.com/scoped-namespace=team-alpha \
  --since=5m -f
```

### Common messages and fixes

| Message | Cause | Fix |
|---|---|---|
| `Error 403: The caller does not have permission` | GSA missing IAM role, or WI binding wrong | Check Step 5 & 6 |
| `Error 403: ... has not enabled billing` | Billing not linked to project | Enable billing in GCP console |
| `Error 404: ... not found` (API resource) | API not enabled | Apply the `Service` KCC resource first, or enable via console |
| `googleapi: Error 400: ...` | Malformed resource spec | Check CRD docs for required fields |
| `workloadIdentityUser binding not found` | WI member string wrong | See section 2 below |

---

## 2. Workload Identity not working

The WI binding member string is the most common mistake. Verify it exactly.

```bash
# What member string does the binding actually use?
gcloud iam service-accounts get-iam-policy \
  kcc-ctrl-team-alpha@YOUR_PROJECT.iam.gserviceaccount.com \
  --format=json | jq '.bindings[] | select(.role=="roles/iam.workloadIdentityUser")'
```

Expected output:
```json
{
  "members": [
    "serviceAccount:YOUR_PROJECT.svc.id.goog[cnrm-system/cnrm-controller-manager-team-alpha]"
  ],
  "role": "roles/iam.workloadIdentityUser"
}
```

Key things to check:
- The Kubernetes namespace in the member string is `cnrm-system` — NOT `team-alpha`
- The KSA suffix is the team namespace: `cnrm-controller-manager-team-alpha`
- The workload pool is `YOUR_PROJECT.svc.id.goog` (not `.iam.gserviceaccount.com`)

```bash
# Verify the KSA annotation on the controller pod
kubectl get pod -n cnrm-system \
  -l cnrm.cloud.google.com/scoped-namespace=team-alpha \
  -o jsonpath='{.items[0].spec.serviceAccountName}'
# Should return: cnrm-controller-manager-team-alpha

kubectl get serviceaccount cnrm-controller-manager-team-alpha \
  -n cnrm-system -o yaml
# Should have annotation:
#   iam.gke.io/gcp-service-account: kcc-ctrl-team-alpha@YOUR_PROJECT.iam.gserviceaccount.com
```

---

## 3. KCC operator pods not starting

```bash
kubectl get pods -n cnrm-system
kubectl describe pod -n cnrm-system <pod-name>
kubectl logs -n cnrm-system <pod-name> --previous
```

If pods are in `CrashLoopBackOff`, the most common causes are:
- `ConfigConnector` object not applied yet — apply it and wait
- Node pool does not have `GKE_METADATA` mode — check node pool config in GCP console

```bash
# Check node pool metadata config
gcloud container node-pools describe default-pool \
  --cluster kcc-poc-cluster --region us-central1 \
  --format='value(config.workloadMetadataConfig.mode)'
# Expected: GKE_METADATA
```

---

## 4. ConfigConnectorContext not being picked up

```bash
# Check status on the ConfigConnectorContext itself
kubectl describe configconnectorcontext \
  configconnectorcontext.core.cnrm.cloud.google.com \
  -n team-alpha
```

If it shows `Healthy=False`, check:
1. The GSA email in the spec is correct and the GSA exists
2. The WI binding for this namespace is in place (section 2 above)
3. Restart the namespace controller: delete and let it recreate

```bash
kubectl delete pod -n cnrm-system \
  -l cnrm.cloud.google.com/scoped-namespace=team-alpha
# Operator will recreate it automatically
```

---

## 5. Terraform apply fails on WI binding

If you see:
```
Error: Error setting IAM policy for service account: googleapi: Error 400:
Service account ... does not exist
```

The GKE cluster workload pool has not propagated yet. Wait 1–2 minutes and re-run `terraform apply`. This is a GCP eventual consistency issue, not a config bug.

---

## 6. General diagnostic commands

```bash
# All KCC resources in a namespace with their ready status
kubectl get gcp -n team-alpha

# All CRDs installed by KCC
kubectl get crds | grep cnrm.cloud.google.com

# ConfigConnector overall health
kubectl describe configconnector \
  configconnector.core.cnrm.cloud.google.com

# Check which GSA a namespace controller is using
kubectl get configconnectorcontext \
  configconnectorcontext.core.cnrm.cloud.google.com \
  -n team-alpha -o jsonpath='{.spec.googleServiceAccount}'
```
