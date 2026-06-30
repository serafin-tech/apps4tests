variable "keycloak_url" {
  description = "URL of the Keycloak server"
  type        = string
  default     = "http://localhost:8080"
}

variable "keycloak_client_id" {
  description = "Keycloak admin client ID (typically admin-cli)"
  type        = string
  default     = "admin-cli"
  sensitive   = true
}

variable "keycloak_client_secret" {
  description = "Keycloak admin client secret"
  type        = string
  default     = ""
  sensitive   = true
}

variable "keycloak_username" {
  description = "Keycloak admin username"
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "keycloak_password" {
  description = "Keycloak admin password"
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "oidc_client_secret" {
  description = "Secret for test_web_app OIDC client"
  type        = string
  default     = "FXv2ugPyXsF2hN46EoAL3bmvx5MiUdHf"
  sensitive   = true
}

variable "realm_enabled" {
  description = "Enable the realm"
  type        = bool
  default     = true
}

variable "realm_ssl_required" {
  description = "SSL requirement for realm"
  type        = string
  default     = "external"
  validation {
    condition     = contains(["none", "external", "all"], var.realm_ssl_required)
    error_message = "SSL required must be 'none', 'external', or 'all'."
  }
}

variable "access_token_lifespan" {
  description = "Access token lifespan in seconds"
  type        = number
  default     = 300
}

variable "access_code_lifespan" {
  description = "Access code lifespan in seconds"
  type        = number
  default     = 60
}

variable "refresh_token_max_reuse" {
  description = "Maximum reuse count for refresh tokens"
  type        = number
  default     = 0
}

variable "sso_session_idle_timeout" {
  description = "SSO session idle timeout in seconds"
  type        = number
  default     = 1800
}

variable "sso_session_max_lifespan" {
  description = "SSO session max lifespan in seconds"
  type        = number
  default     = 36000
}

variable "offline_session_idle_timeout" {
  description = "Offline session idle timeout in seconds"
  type        = number
  default     = 2592000
}

variable "offline_session_max_lifespan" {
  description = "Offline session max lifespan in seconds"
  type        = number
  default     = 5184000
}

variable "default_signature_algorithm" {
  description = "Default signature algorithm for tokens"
  type        = string
  default     = "RS256"
}

variable "brute_force_protected" {
  description = "Enable brute force detection"
  type        = bool
  default     = false
}

variable "registration_allowed" {
  description = "Allow new user registration"
  type        = bool
  default     = false
}

variable "login_with_email_allowed" {
  description = "Allow login with email as username"
  type        = bool
  default     = true
}

variable "duplicate_emails_allowed" {
  description = "Allow duplicate emails"
  type        = bool
  default     = false
}

variable "verify_email" {
  description = "Require email verification"
  type        = bool
  default     = false
}

variable "reset_password_allowed" {
  description = "Allow password reset"
  type        = bool
  default     = false
}

variable "edit_username_allowed" {
  description = "Allow username editing"
  type        = bool
  default     = false
}
