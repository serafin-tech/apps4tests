resource "keycloak_realm" "myorg" {
  realm   = "myorg"
  enabled = var.realm_enabled

  # SSL/TLS
  ssl_required = var.realm_ssl_required

  # Token settings
  access_token_lifespan            = "${var.access_token_lifespan}s"
  access_code_lifespan             = "${var.access_code_lifespan}s"
  access_code_lifespan_user_action = "300s"
  access_code_lifespan_login       = "1800s"

  # Session settings
  sso_session_idle_timeout             = "${var.sso_session_idle_timeout}s"
  sso_session_max_lifespan             = "${var.sso_session_max_lifespan}s"
  offline_session_idle_timeout         = "${var.offline_session_idle_timeout}s"
  offline_session_max_lifespan         = "${var.offline_session_max_lifespan}s"
  offline_session_max_lifespan_enabled = false

  # Refresh token settings
  revoke_refresh_token    = false
  refresh_token_max_reuse = var.refresh_token_max_reuse

  # Action token settings
  action_token_generated_by_admin_lifespan = "43200s"
  action_token_generated_by_user_lifespan  = "300s"

  # Login/Registration settings
  login_with_email_allowed       = var.login_with_email_allowed
  registration_allowed           = var.registration_allowed
  registration_email_as_username = false
  remember_me                    = false
  verify_email                   = var.verify_email
  duplicate_emails_allowed       = var.duplicate_emails_allowed
  reset_password_allowed         = var.reset_password_allowed
  edit_username_allowed          = var.edit_username_allowed

  # Password policy
  password_policy = "length(8) and forceExpiredPasswordChange(365) and lowerCase(1) and digits(1) and specialChars(1) and upperCase(1)"

  # Default signature algorithm
  default_signature_algorithm = var.default_signature_algorithm

  # Email settings
  smtp_server {
    from              = "keycloak@example.com"
    from_display_name = "Keycloak"
    host              = "localhost"
    port              = 25
    starttls          = false
    ssl               = false
  }

  depends_on = []
}

# Custom roles
resource "keycloak_role" "user_role" {
  realm_id    = keycloak_realm.myorg.id
  name        = "user"
  description = "Standard user role"
}

resource "keycloak_role" "admin_role" {
  realm_id    = keycloak_realm.myorg.id
  name        = "admin"
  description = "Administrator role"
}

resource "keycloak_role" "developer_role" {
  realm_id    = keycloak_realm.myorg.id
  name        = "developer"
  description = "Developer role"
}
