output "realm_id" {
  description = "The ID of the myorg realm"
  value       = keycloak_realm.myorg.id
}

output "realm_name" {
  description = "The name of the myorg realm"
  value       = keycloak_realm.myorg.realm
}

output "realm_enabled" {
  description = "Whether the realm is enabled"
  value       = keycloak_realm.myorg.enabled
}

output "oidc_discovery_url" {
  description = "OIDC discovery endpoint"
  value       = "${var.keycloak_url}/realms/myorg/.well-known/openid-configuration"
}

output "admin_console_url" {
  description = "Keycloak admin console URL"
  value       = "${var.keycloak_url}/admin/master/console/"
}

output "realm_management_url" {
  description = "Realm management console URL"
  value       = "${var.keycloak_url}/admin/realms/myorg"
}

output "test_web_app_client_id" {
  description = "Client ID of the test_web_app OIDC client"
  value       = "test_web_app"
}

output "test_web_app_redirect_uri" {
  description = "Redirect URI for test_web_app client"
  value       = "http://localhost:5000/callback"
}

output "ldap_federation_provider_name" {
  description = "LDAP federation provider display name when enabled"
  value       = var.ldap_enabled ? keycloak_ldap_user_federation.openldap[0].name : null
}

output "terraform_state_path" {
  description = "Path to Terraform state file"
  value       = abspath("${path.module}/terraform.tfstate")
  sensitive   = false
}
