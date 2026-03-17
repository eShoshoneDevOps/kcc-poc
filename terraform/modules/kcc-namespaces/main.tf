# kcc-namespaces module
#
# Generates Kubernetes namespace + ConfigConnectorContext manifests
# for each team namespace, substituting the correct GSA email.
#
# This module doesn't apply anything to Kubernetes directly — it writes
# rendered YAML files to a local output directory so you can review them
# before kubectl apply (or pipe them through a GitOps flow).
#
# Usage in root module:
#   module "kcc_namespaces" {
#     source     = "../../modules/kcc-namespaces"
#     project_id = var.project_id
#     namespaces = var.namespaces
#     gsa_emails = module.iam.gsa_emails
#     output_dir = "${path.root}/../../../manifests/namespaces"
#   }

resource "local_file" "namespace_manifest" {
  for_each = toset(var.namespaces)

  filename = "${var.output_dir}/${each.value}.yaml"
  content  = templatefile("${path.module}/templates/namespace.yaml.tftpl", {
    namespace   = each.value
    project_id  = var.project_id
    gsa_email   = var.gsa_emails[each.value]
  })
}
