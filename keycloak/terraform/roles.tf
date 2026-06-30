# Role composites and mappings
# Note: keycloak/keycloak provider doesn't have role_composites resource
# Instead, roles are simply defined and users can be assigned multiple roles

# Example: Grant roles to user (when user is created)
# This would be done via keycloak_user_roles resource when users are created

# For now, we just define available roles (done in realm.tf)
# Users can be assigned roles via Admin Console or Terraform keycloak_user_roles
