# SAML Client Import Guide

## Quick Start (Automated)

The easiest way to set up the SAML client is to use the provided import script:

```bash
cd keycloak/flask-saml-app
bash import-saml-client.sh
```

The script will:
1. ✅ Authenticate with Keycloak
2. ✅ Import the SAML client definition from `saml-client-import.json`
3. ✅ Configure all protocol mappers automatically
4. ✅ Set up the correct redirect URIs and ACS URL

**Expected output:**
```
🔑 Authenticating with Keycloak...
✅ Authenticated
📦 Importing SAML client...
✅ SAML client imported successfully!
   Client ID: b3e7be83-59b6-4a02-a34d-c2298356f009

Next steps:
1. Create a test user in Keycloak
2. Visit http://localhost:5001
3. Click 'Login with Keycloak (SAML)'
4. Sign in with test user credentials
```

## Manual Import (GUI)

If you prefer to import manually through the Keycloak Admin Console:

### Step 1: Access Admin Console
- Open http://localhost:8080/admin/master/console
- Login with admin/admin

### Step 2: Import Client
1. Select realm: **myorg**
2. Go to **Clients** → **Create client**
3. Click **Next**
4. Upload file: Select `saml-client-import.json`
5. Click **Import**

### Step 3: Verify Configuration
1. Client should appear as **Flask SAML App**
2. Check **Settings** tab:
   - Client ID: `b3e7be83-59b6-4a02-a34d-c2298356f009` (UUID)
   - Root URL: `http://localhost:5001`
   - Valid Redirect URIs: `http://localhost:5001/acs`

3. Check **Client Scopes** tab - should see 4 protocol mappers:
   - email
   - givenName
   - familyName
   - username

## Create Test User

### Via API (Recommended)

```bash
# Set credentials
export KEYCLOAK_URL="http://localhost:8080"
export REALM="myorg"
export ADMIN_USER="admin"
export ADMIN_PASS="admin"

# Get auth token
TOKEN=$(curl -s -X POST \
  "$KEYCLOAK_URL/realms/master/protocol/openid-connect/token" \
  -d "client_id=admin-cli" \
  -d "username=$ADMIN_USER" \
  -d "password=$ADMIN_PASS" \
  -d "grant_type=password" | jq -r '.access_token')

# Create user
curl -s -X POST \
  "$KEYCLOAK_URL/admin/realms/$REALM/users" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "email": "testuser@example.com",
    "firstName": "Test",
    "lastName": "User",
    "enabled": true
  }'

# Get user ID
USER_ID=$(curl -s -X GET \
  "$KEYCLOAK_URL/admin/realms/$REALM/users?username=testuser" \
  -H "Authorization: Bearer $TOKEN" | jq -r '.[0].id')

# Set password
curl -s -X PUT \
  "$KEYCLOAK_URL/admin/realms/$REALM/users/$USER_ID/reset-password" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "password",
    "value": "testuser123",
    "temporary": false
  }'
```

### Via GUI

1. Admin Console → myorg realm → **Users** → **Create user**
2. **Username**: testuser
3. **Email**: testuser@example.com
4. **First Name**: Test
5. **Last Name**: User
6. **Enabled**: ON
7. Click **Create**
8. Go to **Credentials** tab → **Set password**:
   - **Password**: testuser123
   - **Temporary**: OFF
   - Click **Set Password**

## Test SAML Login Flow

1. **Start the Flask SAML app** (if not already running):
   ```bash
   docker compose -f compose-saml.yaml up -d --build
   ```

2. **Open Flask app** in browser: http://localhost:5001

3. **Click "Login with Keycloak (SAML)"** button

4. **Keycloak login page** should appear - sign in with:
   - **Username**: testuser
   - **Password**: testuser123

5. **After authentication**, Flask app should display:
   - User attributes (email, name, username)
   - SAML session information
   - Raw SAML attributes

## Troubleshooting

### "Page not found" on login click
- Verify Flask SAML app is running: `docker compose -f compose-saml.yaml ps`
- Check app logs: `docker compose -f compose-saml.yaml logs saml-flask-app`
- Verify Keycloak is running: `docker compose ps`

### "Invalid SAML Response"
- Ensure SAML client is properly configured in Keycloak
- Check that protocol mappers are set up correctly
- Verify ACS URL matches exactly: `http://localhost:5001/acs`

### User attributes not appearing
- Check protocol mappers in client configuration
- Ensure Keycloak user has firstName, lastName, email fields populated
- Check Flask app logs for attribute extraction errors

### SAML assertion signature validation failed
- Verify Keycloak SAML certificate is being fetched correctly
- Check app logs for certificate extraction issues
- Ensure Keycloak realm metadata is accessible at:
  `http://localhost:8080/realms/myorg/protocol/saml/descriptor`

## Files Included

- `saml-client-import.json` - SAML client definition (importable JSON)
- `import-saml-client.sh` - Bash script for automated import via REST API
- This file - Complete import and testing guide

## Environment Variables (for import script)

Override defaults by setting these before running import:

```bash
export KEYCLOAK_URL="http://localhost:8080"      # Default
export KEYCLOAK_ADMIN="admin"                     # Default
export KEYCLOAK_ADMIN_PASSWORD="admin"            # Default
bash import-saml-client.sh
```
