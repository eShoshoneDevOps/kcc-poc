output "gsa_emails" {
  description = "GSA email addresses keyed by namespace name"
  value       = { for ns, sa in google_service_account.kcc_ctrl : ns => sa.email }
}
