# Keycloak Terraform Configuration - Complete Guide

Infrastructure-as-Code for Keycloak realm configuration using the official Keycloak Terraform provider.

## Overview

This directory contains Terraform configurations that manage:
- **Realm**: `myorg` realm settings and roles
- **OIDC Client**: `test_web_app` with OAuth2 configuration
- **SAML Client**: `Flask SAML App` with SAML 2.0 configuration
- **Protocol Mappers**: User attribute mappings for tokens
- **Client Roles**: Custom role definitions

**Why Terraform?**
- Realm configuration as code (reproducible, version-controllable)
- No manual admin console clicks needed
- Easy to scale (create realms in bulk)
- Disaster recovery: re-apply to restore configuration

---

## Quick Start

### Prerequisites

1. **Keycloak stack running**:
   ```bash
   cd ..  # Back to keycloak/
   docker compose up -d --build
   ```

2. **Wait for Keycloak to be ready**:
   ```bash
   until docker compose exec -T keycloak-1 curl -sf http://localhost:9000/health/ready >/dev/null 2>&1; do
     echo "Waiting..."; sleep 3
   done
   ```

3. **Terraform installed** (v1.0+):
   ```bash
   terraform version
   ```

### Apply Configuration

```bash
# From keycloak/terraform/ directory
cd terraform

# Initialize Terraform (downloads provider)
terraform init

# Review what will be created
terraform plan

# Apply configuration
terraform apply

# Or use the wrapper script
../scripts/apply-terraform.sh
```

---

## Files Explained

### `main.tf` — Provider Configuration

```hcl
terraform {
  required_providers {
    keycloak = {
      source  = "mrparkers/keycloak"
      version = "~> 4.4"
    }
  }
}

provider "keycloak" {
  client_id     = var.keycloak_client_id
  client_secret = var.keycloak_client_secret
  username      = var.keycloak_username
  password      = var.keycloak_password
  url           = var.keycloak_url
  realm         = "master"  # Auth via master realm
}
```

**Key Points:**
- Uses admin-cli client for authentication
- Connects to `master` realm (admin realm) for configuration
- Credentials come from `variables.tf`

### `variables.tf` — Input Variables

| Variable | Default | Source | Purpose |
|----------|---------|--------|---------|
| `keycloak_url` | `http://localhost:8080` | ENV | Keycloak base URL |
| `keycloak_client_id` | `admin-cli` | ENV | Admin client |
| `keycloak_username` | `admin` | ENV | Admin username |
| `keycloak_password` | `admin` | ENV | Admin password |
| `oidc_client_secret` | From vars | ENV | OIDC client secret |
| `saml_client_name` | `Flask SAML App` | vars | SAML client display name |

**Override via environment variables:**

```bash
export TF_VAR_keycloak_password="your-admin-password"
export TF_VAR_oidc_client_secret="your-oidc-secret"
terraform apply
```

**Or via .tfvars file:**

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
terraform apply -var-file="terraform.tfvars"
```

### `realm.tf` — Realm & Roles

Creates the `myorg` realm with custom roles:

```hcl
resource "keycloak_realm" "myorg" {
  realm = "myorg"
  enabled = true
  display_name = "My Organization"
  display_name_html = "My Organization"
  
  # Access and refresh token lifespans
  access_token_lifespan = 300         # 5 minutes
  refresh_token_lifespan = 2592000   # 30 days
  
  # Password policy
  password_policy = "length(8) and upper and lower and number and special"
  
  # Account settings
  account_theme = "keycloak.v2"
}

resource "keycloak_custom_user_federation" "myorg_roles" {
  realm_id = keycloak_realm.myorg.id
  # ... role definitions
}
```

**Outputs:**
- Realm ID
- Realm name (`myorg`)

### `clients.tf` — OIDC Client Configuration

Creates the OIDC client `test_web_app`:

```hcl
resource "keycloak_openid_client" "oidc_app" {
  realm_id = keycloak_realm.myorg.id
  client_id = "test_web_app"
  name = "Test Web App (OIDC)"
  
  # OIDC protocol
  access_type = "CONFIDENTIAL"  # Client secret required
  standard_flow_enabled = true  # Authorization Code flow
  implicit_flow_enabled = false
  direct_access_grants_enabled = false
  
  # Redirect URI (Flask callback)
  valid_redirect_uris = [
    "http://localhost:5000/callback"
  ]
  
  # CORS origins
  web_origins = [
    "http://localhost:5000"
  ]
}

resource "keycloak_openid_client_secret" "oidc_secret" {
  realm_id = keycloak_realm.myorg.id
  client_id = keycloak_openid_client.oidc_app.id
  # Secret value from variable
}
```

**PKCE Support:**
- Handled by Flask app (Authlib library)
- Terraform enables `standard_flow_enabled = true`

**Protocol Mappers:**
```hcl
resource "keycloak_openid_user_attribute_protocol_mapper" "user_email" {
  realm_id = keycloak_realm.myorg.id
  client_id = keycloak_openid_client.oidc_app.id
  name = "email"
  protocol_mapper = "oidc-usermodel-attribute-mapper"
  claim_name = "email"
  user_attribute = "email"
  # ... add to tokens
}
```

Maps Keycloak user attributes to JWT claims:
- `email` → `email` claim
- `given_name` → `given_name` claim
- `family_name` → `family_name` claim

### `roles.tf` — Custom Roles

Defines custom application roles (if needed):

```hcl
resource "keycloak_role" "admin" {
  realm_id = keycloak_realm.myorg.id
  name = "admin"
  description = "Admin role"
}

resource "keycloak_role" "user" {
  realm_id = keycloak_realm.myorg.id
  name = "user"
  description = "Regular user"
}
```

Later, users can be assigned roles via Keycloak admin console.

### `outputs.tf` — Post-Apply Information

After `terraform apply`, displays:

```hcl
output "realm_name" {
  value = keycloak_realm.myorg.realm
}

output "oidc_client_id" {
  value = keycloak_openid_client.oidc_app.client_id
}

output "oidc_client_secret" {
  sensitive = true
  value = keycloak_openid_client_secret.oidc_secret.client_secret
}

output "saml_entity_id" {
  value = keycloak_saml_client.saml_app.entity_id
}

# ... and more
```

**View outputs:**

```bash
terraform output
terraform output -json
terraform output oidc_client_secret  # Get specific output
```

---

## Common Tasks

### 1. Create a New OIDC Client

Add to `clients.tf`:

```hcl
resource "keycloak_openid_client" "new_client" {
  realm_id = keycloak_realm.myorg.id
  client_id = "new-app"
  name = "New Application"
  access_type = "CONFIDENTIAL"
  standard_flow_enabled = true
  valid_redirect_uris = [
    "http://new-app:3000/callback"
  ]
}
```

Then apply:

```bash
terraform apply -target=keycloak_openid_client.new_client
```

### 2. Modify Token Lifespan

Edit `realm.tf`:

```hcl
access_token_lifespan = 600          # 10 minutes (was 5)
refresh_token_lifespan = 7200        # 2 hours (was 30 days)
```

Apply:

```bash
terraform apply
```

### 3. Add User Attribute Mapper

Add to `clients.tf`:

```hcl
resource "keycloak_openid_user_attribute_protocol_mapper" "user_phone" {
  realm_id = keycloak_realm.myorg.id
  client_id = keycloak_openid_client.oidc_app.id
  name = "phone_number"
  protocol_mapper = "oidc-usermodel-attribute-mapper"
  claim_name = "phone_number"
  user_attribute = "phone"
  add_to_id_token = true
  add_to_access_token = true
}
```

Apply:

```bash
terraform apply
```

### 4. Export Configuration

```bash
# Create a backup state file
terraform state pull > keycloak-backup.json

# List all resources
terraform state list

# Show specific resource
terraform state show keycloak_realm.myorg
```

---

## Terraform State

### State File Location

```
keycloak/terraform/
├── terraform.tfstate        ← Current state (production data!)
├── terraform.tfstate.backup ← Previous state (auto-backed up)
└── .terraform/              ← Provider cache
```

**⚠️ IMPORTANT**: Never commit `terraform.tfstate` to git!

Add to `.gitignore`:

```
terraform.tfstate*
tfplan
.terraform/
```

### Remote State (for teams)

For multi-person use, store state in shared backend:

```hcl
terraform {
  backend "s3" {
    bucket = "my-terraform-state"
    key    = "keycloak/terraform.tfstate"
    region = "eu-west-1"
    encrypt = true
  }
}
```

Or use Terraform Cloud:

```hcl
terraform {
  cloud {
    organization = "my-org"
    workspaces {
      name = "keycloak"
    }
  }
}
```

---

## Workflows

### Workflow 1: Apply to Fresh Keycloak

```bash
# 1. Start Keycloak
docker compose up -d --build

# 2. Wait for ready
until docker compose exec -T keycloak-1 curl -sf http://localhost:9000/health/ready >/dev/null; do
  sleep 2
done

# 3. Apply Terraform
cd terraform
terraform init
terraform apply

# 4. Check outputs
terraform output
```

### Workflow 2: Modify Realm Config

```bash
# 1. Edit configuration (e.g., modify clients.tf)
vi clients.tf

# 2. Review changes
terraform plan

# 3. Apply
terraform apply

# 4. Verify in admin console or via API
curl http://localhost:8080/admin/realms/myorg -u admin:admin
```

### Workflow 3: Destroy and Recreate

```bash
# WARNING: This deletes all Keycloak configuration!

# Plan destruction
terraform plan -destroy

# Destroy resources
terraform destroy

# Re-apply from scratch
terraform apply
```

---

## Troubleshooting

### "Error: Unable to authenticate with Keycloak"

**Cause**: Wrong credentials or Keycloak not reachable

**Fix**:
```bash
# Verify Keycloak is up
curl http://localhost:8080/health

# Verify admin credentials
curl -X POST http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=admin" \
  -d "grant_type=password"

# Override provider config
export TF_VAR_keycloak_url="http://localhost:8080"
export TF_VAR_keycloak_username="admin"
export TF_VAR_keycloak_password="admin"
terraform apply
```

### "Error: Resource already exists"

**Cause**: Manually created resource conflicts with Terraform

**Fix**:
```bash
# Import existing resource
terraform import keycloak_realm.myorg myorg

# Or delete manually and re-apply
terraform apply -replace=keycloak_realm.myorg
```

### "Error: Invalid JWT"

**Cause**: Keycloak session expired or auth token invalid

**Fix**:
```bash
# Force re-authentication
terraform destroy
terraform apply
```

### State Corruption

**Cause**: Manual changes to terraform.tfstate file

**Fix**:
```bash
# Restore from backup
cp terraform.tfstate.backup terraform.tfstate

# Or refresh state from Keycloak
terraform refresh
```

---

## Best Practices

1. **Version Control**: Commit `.tf` files, not `.tfstate`
   ```bash
   git add *.tf terraform.tfvars.example
   git ignore terraform.tfstate*
   ```

2. **Code Review**: Use `terraform plan` for review before apply
   ```bash
   terraform plan -out=tfplan
   # Review tfplan
   terraform apply tfplan
   ```

3. **Separate Concerns**: Use workspaces for different environments
   ```bash
   terraform workspace new staging
   terraform workspace select staging
   terraform apply
   ```

4. **Test Changes**: Apply to dev first, then prod
   ```bash
   terraform plan -var="env=dev"
   terraform plan -var="env=prod"
   ```

5. **Document Changes**: Add comments to `.tf` files
   ```hcl
   # Added SAML client for new integrations (2026-06-30)
   resource "keycloak_saml_client" "new_saml" {
     # ...
   }
   ```

---

## Integration with DevOps

### GitHub Actions Example

```yaml
name: Keycloak Terraform

on: [pull_request, push]

jobs:
  terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      
      - uses: hashicorp/setup-terraform@v2
        with:
          terraform_version: 1.5.0
      
      - name: Terraform Format
        run: terraform fmt -check
      
      - name: Terraform Plan
        working-directory: keycloak/terraform
        run: terraform plan -out=tfplan
        env:
          TF_VAR_keycloak_url: http://localhost:8080
          TF_VAR_keycloak_password: ${{ secrets.KEYCLOAK_ADMIN_PASSWORD }}
      
      - name: Terraform Apply (on main)
        if: github.ref == 'refs/heads/main' && github.event_name == 'push'
        working-directory: keycloak/terraform
        run: terraform apply tfplan
```

### Local Apply Script

See `../scripts/apply-terraform.sh` for wrapper that:
- Checks dependencies
- Validates syntax
- Applies configuration
- Shows outputs

---

## References

- [Terraform Keycloak Provider](https://registry.terraform.io/providers/mrparkers/keycloak/latest/docs)
- [Keycloak Admin API](https://www.keycloak.org/docs-api/latest/rest-api/index.html)
- [Terraform Best Practices](https://www.terraform.io/cloud-docs/recommended-practices)
- [Keycloak Configuration](https://www.keycloak.org/docs/latest/server_admin/)

## Files

- **main.tf**: Provider and version constraints
- **variables.tf**: Input variable definitions
- **realm.tf**: Realm and custom roles
- **clients.tf**: OIDC and SAML client configurations
- **outputs.tf**: Output values after apply
- **terraform.tfvars.example**: Example variable values
- **.gitignore**: Git exclusions
- **README.md**: This file
