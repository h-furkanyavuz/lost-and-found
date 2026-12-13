output "client_id" {
  description = "Put this in the GitHub variable ENTRA_CLIENT_ID."
  value       = azuread_application.lostfound.client_id
}

output "tenant_id" {
  description = "Put this in the GitHub variable ENTRA_TENANT_ID."
  value       = data.azuread_client_config.current.tenant_id
}

output "api_scope" {
  value = "api://${azuread_application.lostfound.client_id}/access_as_user"
}
