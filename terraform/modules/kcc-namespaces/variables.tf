variable "project_id" {
  description = "GCP project ID — written into the cnrm.cloud.google.com/project-id annotation"
  type        = string
}

variable "namespaces" {
  description = "List of namespace names to generate manifests for"
  type        = list(string)
}

variable "gsa_emails" {
  description = "Map of namespace name → GSA email (output from the iam module)"
  type        = map(string)
}

variable "output_dir" {
  description = "Local directory to write rendered YAML files into"
  type        = string
  default     = "manifests/namespaces"
}
