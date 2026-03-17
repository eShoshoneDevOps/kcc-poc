# ── Google Service Accounts (one per namespace) ───────────────────────────────

resource "google_service_account" "kcc_ctrl" {
  for_each     = toset(var.namespaces)
  account_id   = "kcc-ctrl-${each.value}"
  display_name = "KCC controller for namespace ${each.value}"
  project      = var.project_id
}

# ── Project IAM role binding ──────────────────────────────────────────────────
# roles/editor is used here for POC speed.
# For a realistic deployment, replace with the minimal set of resource-specific
# roles that match the KCC manifests you plan to apply:
#   e.g. roles/pubsub.admin, roles/storage.admin, etc.

resource "google_project_iam_member" "kcc_editor" {
  for_each = toset(var.namespaces)
  project  = var.project_id
  role     = "roles/editor"
  member   = "serviceAccount:${google_service_account.kcc_ctrl[each.value].email}"
}

# ── Workload Identity binding (KSA → GSA) ─────────────────────────────────────
#
# The KSA name pattern for KCC namespaced mode is:
#   cnrm-controller-manager-{namespace}
#
# The KSA always lives in the "cnrm-system" Kubernetes namespace,
# NOT in the target team namespace — this is the most common source of mistakes.
#
# Member string format:
#   serviceAccount:{project}.svc.id.goog[{k8s_namespace}/{ksa_name}]

resource "google_service_account_iam_member" "wi" {
  for_each = toset(var.namespaces)

  service_account_id = google_service_account.kcc_ctrl[each.value].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[cnrm-system/cnrm-controller-manager-${each.value}]"
}
