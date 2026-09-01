resource "keycloak_ldap_user_federation" "openldap" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                = keycloak_realm.myorg.id
  name                    = var.ldap_federation_name
  enabled                 = true
  priority                = 0
  vendor                  = var.ldap_vendor
  connection_url          = var.ldap_connection_url
  users_dn                = var.ldap_users_dn
  bind_dn                 = var.ldap_bind_dn
  bind_credential         = var.ldap_bind_credential
  edit_mode               = var.ldap_edit_mode
  import_enabled          = var.ldap_import_enabled
  search_scope            = var.ldap_search_scope
  username_ldap_attribute = var.ldap_username_ldap_attribute
  rdn_ldap_attribute      = var.ldap_rdn_ldap_attribute
  uuid_ldap_attribute     = var.ldap_uuid_ldap_attribute
  user_object_classes     = var.ldap_user_object_classes
  full_sync_period        = var.ldap_full_sync_period
  changed_sync_period     = var.ldap_changed_sync_period
  delete_default_mappers  = true
  trust_email             = true

  depends_on = [keycloak_realm.myorg]
}

resource "keycloak_ldap_user_attribute_mapper" "openldap_username" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                    = keycloak_realm.myorg.id
  ldap_user_federation_id     = keycloak_ldap_user_federation.openldap[0].id
  name                        = "ldap-username"
  ldap_attribute              = var.ldap_username_ldap_attribute
  user_model_attribute        = "username"
  read_only                   = true
  always_read_value_from_ldap = true
}

resource "keycloak_ldap_user_attribute_mapper" "openldap_email" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                    = keycloak_realm.myorg.id
  ldap_user_federation_id     = keycloak_ldap_user_federation.openldap[0].id
  name                        = "ldap-email"
  ldap_attribute              = "mail"
  user_model_attribute        = "email"
  read_only                   = true
  always_read_value_from_ldap = true
}

resource "keycloak_ldap_user_attribute_mapper" "openldap_first_name" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                    = keycloak_realm.myorg.id
  ldap_user_federation_id     = keycloak_ldap_user_federation.openldap[0].id
  name                        = "ldap-first-name"
  ldap_attribute              = "givenName"
  user_model_attribute        = "firstName"
  read_only                   = true
  always_read_value_from_ldap = true
}

resource "keycloak_ldap_user_attribute_mapper" "openldap_last_name" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                    = keycloak_realm.myorg.id
  ldap_user_federation_id     = keycloak_ldap_user_federation.openldap[0].id
  name                        = "ldap-last-name"
  ldap_attribute              = "sn"
  user_model_attribute        = "lastName"
  read_only                   = true
  always_read_value_from_ldap = true
}

resource "keycloak_ldap_group_mapper" "openldap_groups" {
  count = var.ldap_enabled ? 1 : 0

  realm_id                       = keycloak_realm.myorg.id
  ldap_user_federation_id        = keycloak_ldap_user_federation.openldap[0].id
  name                           = "ldap-groups"
  ldap_groups_dn                 = var.ldap_groups_dn
  group_name_ldap_attribute      = var.ldap_group_name_ldap_attribute
  group_object_classes           = var.ldap_group_object_classes
  membership_ldap_attribute      = var.ldap_group_membership_ldap_attribute
  membership_user_ldap_attribute = var.ldap_group_membership_user_ldap_attribute
  ignore_missing_groups          = true
}
