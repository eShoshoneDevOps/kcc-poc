# Post-POC next steps

Once the POC validates the KCC + GKE + WI stack, here is a prioritised path
toward a production-grade setup.

---

## 1. Move from `roles/editor` to least privilege

The POC uses `roles/editor` on each GSA for speed. Replace with the minimal
set of roles that match what each namespace's KCC manifests actually manage.

Example: a namespace that only manages Pub/Sub topics and subscriptions:

```hcl
resource "google_project_iam_member" "pubsub_only" {
  for_each = toset(["team-alpha"])
  project  = var.project_id
  role     = "roles/pubsub.admin"
  member   = "serviceAccount:${google_service_account.kcc_ctrl[each.value].email}"
}
```

Approach: run `kubectl get gcp -n <namespace>` after POC, list all resource
kinds, then map kinds to the minimum IAM roles needed for create/update/delete.

---

## 2. Separate host and managed projects

The POC runs everything in one project. For stronger blast-radius isolation:

```
host project        — GKE cluster, KCC operator, operator GSAs
managed project A   — team-alpha targets this project
managed project B   — team-beta targets this project
```

Change the namespace annotation:
```yaml
cnrm.cloud.google.com/project-id: "managed-project-a"
```

The GSA for team-alpha gets roles in `managed-project-a`, not the host project.
This means a compromised namespace controller can only affect its managed project.

---

## 3. Add GitOps flow

Replace `kubectl apply` with a GitOps controller (Flux or ArgoCD) watching
the `manifests/` directory. Workflow:

```
PR opened → CI validates manifests (kubeval/kpt) → merge → GitOps sync
→ KCC reconciles → GCP resource created/updated
```

Drift detection is automatic: if someone manually changes a GCP resource,
KCC will overwrite it on the next reconcile cycle. This is intentional.

---

## 4. Admission controls and policy guardrails

Add policy checks before KCC manifests can land in the cluster:

- **Config Policy Controller** (KCC-native): enforce org policies via Kubernetes
- **Kyverno or OPA/Gatekeeper**: validate KCC resource specs before admission
  - Example: require all StorageBuckets to have `uniformBucketLevelAccess: true`
  - Example: deny resources targeting projects outside an allowlist

---

## 5. Monitoring reconciliation failures

KCC exposes Prometheus metrics via the controller pods. Key metrics:

| Metric | What it means |
|---|---|
| `cnrm_controller_reconcile_total` | Total reconcile attempts (label: `resource_type`) |
| `cnrm_controller_reconcile_errors_total` | Failed reconciles — alert on this |
| `cnrm_controller_ready_resources` | Resources currently in Ready=True state |

Add a Cloud Monitoring alert:
```bash
gcloud alpha monitoring policies create \
  --notification-channels=YOUR_CHANNEL \
  --display-name="KCC reconcile errors" \
  --condition-display-name="Reconcile error rate > 0" \
  --condition-filter='metric.type="kubernetes.io/container/...'
```

---

## 6. Resource naming and label standards

Establish a labelling convention enforced via Kyverno/Gatekeeper:

```yaml
metadata:
  labels:
    managed-by: kcc
    team: alpha              # maps to namespace
    env: prod                # enforced to be one of: dev/staging/prod
    cost-center: "1234"      # required for billing attribution
```

---

## 7. Tighten KSA permissions in the cluster

The `cnrm-controller-manager-{namespace}` KSAs currently have broad RBAC
(granted by the KCC operator). For stronger in-cluster isolation, audit
the ClusterRoleBindings and namespace-scope RoleBindings created by the
operator and remove any permissions not needed for your resource kinds.

```bash
kubectl get clusterrolebindings | grep cnrm
kubectl get rolebindings -n team-alpha | grep cnrm
```
