output "manifest_paths" {
  description = "Paths to the generated namespace manifest files"
  value       = { for ns, f in local_file.namespace_manifest : ns => f.filename }
}
