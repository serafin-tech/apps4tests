# Keycloak Terraform configuration

This directory manages Keycloak realm configuration for `myorg` using the official `keycloak/keycloak` provider.

## Usage

1. Start the stack from `../`:
   - `docker compose up -d --build`
2. Apply configuration:
   - `../scripts/apply-terraform.sh`

## Environment overrides

Provider/auth values can be overridden with `TF_VAR_*` variables, for example:

```sh
export TF_VAR_keycloak_url="http://localhost:8080"
export TF_VAR_keycloak_client_id="admin-cli"
export TF_VAR_keycloak_username="admin"
export TF_VAR_keycloak_password="admin"
export TF_VAR_oidc_client_secret="your-client-secret"
```

## Files

- `main.tf` provider and backend
- `realm.tf` realm settings and custom realm roles
- `clients.tf` OIDC client and scope mappings
- `variables.tf` input variables
- `outputs.tf` post-apply outputs
