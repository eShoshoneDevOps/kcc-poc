variable "project_id" {
  description = "GCP project ID for the POC"
  type        = string
}

variable "region" {
  description = "GCP region for the GKE cluster"
  type        = string
  default     = "us-central1"
}

variable "cluster_name" {
  description = "GKE cluster name"
  type        = string
  default     = "kcc-poc-cluster"
}

variable "namespaces" {
  description = "List of Kubernetes namespaces — one GSA and ConfigConnectorContext will be created per namespace"
  type        = list(string)
  default     = ["team-alpha", "team-beta"]
}
