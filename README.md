# KCC on GKE POC

**Architecture:** Manual KCC operator · Namespaced mode · Terraform + gcloud/kubectl

```
kcc-poc/
├── terraform/
│   ├── environments/
│   │   └── poc/                  # Root module — wire everything together
│   │       ├── main.tf
│   │       ├── variables.tf
│   │       └── terraform.tfvars
│   └── modules/
│       ├── gke/                  # GKE cluster with Workload Identity
│       ├── iam/                  # GSAs + project roles + WI bindings
│       └── kcc-namespaces/       # Namespace + ConfigConnectorContext per team
├── manifests/
│   ├── operator/                 # KCC operator install bundle
│   ├── config-connector/         # ConfigConnector cluster object
│   ├── namespaces/               # Namespace + ConfigConnectorContext YAMLs
│   └── resources/                # Test KCC resources (PubSubTopic etc.)
└── scripts/
    ├── apply.sh                  # Full end-to-end apply
    └── teardown.sh               # Safe teardown in correct order
```

## Prerequisites

- `gcloud` CLI authenticated (`gcloud auth application-default login`)
- `kubectl` installed
- `terraform` >= 1.5
- Project with billing enabled

## Quick start

```bash
# 1. Configure
cp terraform/environments/poc/terraform.tfvars.example \
   terraform/environments/poc/terraform.tfvars
# Edit terraform.tfvars with your project_id

# 2. Full apply (Terraform + KCC install + manifests)
./scripts/apply.sh

# 3. Verify
kubectl get pods -n cnrm-system
kubectl get pubsubtopic -n team-alpha

# 4. Teardown (order matters — see scripts/teardown.sh)
./scripts/teardown.sh
```

## Validation checklist

- [ ] Project exists and billing enabled
- [ ] APIs enabled
- [ ] GKE cluster running with WI (`GKE_METADATA` on node pool)
- [ ] KCC operator pods ready in `cnrm-system`
- [ ] GSAs created, `roles/editor` bound
- [ ] `roles/iam.workloadIdentityUser` binding per namespace
- [ ] Namespace annotation `cnrm.cloud.google.com/project-id` set
- [ ] `ConfigConnectorContext` applied per namespace
- [ ] PubSubTopic `Ready=True`
- [ ] Topic visible in GCP console
