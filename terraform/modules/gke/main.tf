resource "google_container_cluster" "main" {
  name     = var.cluster
  location = var.region
  project  = var.project_id

  # Workload Identity at cluster level
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Remove the default node pool so we can create one with WI metadata config
  remove_default_node_pool = true
  initial_node_count       = 1

  # Required for KCC operator to use the GKE metadata server
  logging_service    = "logging.googleapis.com/kubernetes"
  monitoring_service = "monitoring.googleapis.com/kubernetes"

  deletion_protection = false
}

resource "google_container_node_pool" "main" {
  name       = "default-pool"
  cluster    = google_container_cluster.main.name
  location   = var.region
  project    = var.project_id
  node_count = 2

  node_config {

    machine_type = "e2-standard-2"
    disk_size_gb = 50 
    disk_type    = "pd-standard"

    # GKE_METADATA enables Workload Identity on the nodes.
    # This is SEPARATE from the cluster-level workload_identity_config.
    # Both are required. Without GKE_METADATA here, pods on these nodes
    # cannot use Workload Identity even if the cluster setting is on.
    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
