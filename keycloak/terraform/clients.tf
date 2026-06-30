# Custom OIDC Client: test_web_app (Flask OIDC demo app)
resource "keycloak_openid_client" "test_web_app" {
  realm_id                      = keycloak_realm.myorg.id
  client_id                     = "test_web_app"
  name                          = "Test Web App"
  description                   = "Flask OIDC demo application"
  enabled                       = true

  # Access type
  access_type                   = "CONFIDENTIAL"
  
  # Redirect and Web Origins
  valid_redirect_uris           = [
    "http://localhost:5000/callback",
    "http://localhost:5000/*"
  ]
  web_origins                   = [
    "http://localhost:5000"
  ]

  # OIDC Standard Flow (Authorization Code)
  standard_flow_enabled         = true
  implicit_flow_enabled         = false
  direct_access_grants_enabled  = false
  service_accounts_enabled      = false

  # Token settings
  access_token_lifespan         = 300
  
  # Refresh token
  use_refresh_tokens            = true

  # Backchannel logout
  backchannel_logout_session_required = true

  # Other settings
  consent_required              = false
  client_authenticator_type     = "client-secret"
  client_secret                 = var.oidc_client_secret

  # Full scope allowed
  full_scope_allowed            = false

  depends_on = [keycloak_realm.myorg]
}

# Default client scopes for test_web_app
resource "keycloak_openid_client_default_scopes" "default_scopes" {
  realm_id  = keycloak_realm.myorg.id
  client_id = keycloak_openid_client.test_web_app.id

  default_scopes = [
    "web-origins",
    "profile",
    "roles",
    "email"
  ]

  depends_on = [keycloak_openid_client.test_web_app]
}

# Optional client scopes
resource "keycloak_openid_client_optional_scopes" "optional_scopes" {
  realm_id  = keycloak_realm.myorg.id
  client_id = keycloak_openid_client.test_web_app.id

  optional_scopes = [
    "address",
    "phone",
    "offline_access"
  ]

  depends_on = [keycloak_openid_client.test_web_app]
}
