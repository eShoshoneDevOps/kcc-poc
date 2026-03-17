terraform {
  required_version = ">= 1.5"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ── APIs ──────────────────────────────────────────────────────────────────────

resource "google_project_service" "apis" {
  for_each = toset([
    "container.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "serviceusage.googleapis.com",
    "pubsub.googleapis.com",
  ])
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# ── GKE cluster ───────────────────────────────────────────────────────────────

module "gke" {
  source     = "../../modules/gke"
  project_id = var.project_id
  region     = var.region
  cluster    = var.cluster_name

  depends_on = [google_project_service.apis]
}

# ── IAM: GSAs, project roles, WI bindings ────────────────────────────────────

module "iam" {
  source     = "../../modules/iam"
  project_id = var.project_id
  namespaces = var.namespaces

  depends_on = [module.gke]
}

# ── Namespace manifests (rendered YAML, ready for kubectl apply) ──────────────
# Writes manifests/namespaces/{namespace}.yaml with real project ID and GSA
# emails substituted in. The apply.sh script picks these up automatically.

module "kcc_namespaces" {
  source     = "../../modules/kcc-namespaces"
  project_id = var.project_id
  namespaces = var.namespaces
  gsa_emails = module.iam.gsa_emails
  output_dir = "${path.root}/../../../manifests/namespaces"

  depends_on = [module.iam]
}

# ── Outputs ───────────────────────────────────────────────────────────────────

output "kubeconfig_cmd" {
  value = "gcloud container clusters get-credentials ${var.cluster_name} --region ${var.region} --project ${var.project_id}"
}

output "gsa_emails" {
  value = module.iam.gsa_emails
}

output "namespace_manifest_paths" {
  value = module.kcc_namespaces.manifest_paths
}
