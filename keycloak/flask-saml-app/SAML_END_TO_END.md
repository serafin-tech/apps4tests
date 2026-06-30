# SAML 2.0 End-to-End Setup Guide

Complete guide for configuring and testing SAML 2.0 authentication with Keycloak and the Flask SAML demo app.

## Overview

This guide covers:
- **SAML Client Setup**: Creating a SAML 2.0 Service Provider in Keycloak
- **Metadata Exchange**: How SAML clients and IdP discover each other
- **Attributes Mapping**: Configuring user attributes in SAML assertions
- **Testing**: Full SAML login flow verification
- **Troubleshooting**: Common SAML issues and fixes

---

## Prerequisites

1. **Keycloak HA stack running**:
   ```bash
   cd /home/serafin/work/apps4tests/keycloak
   docker compose up -d --build
   ```

2. **Keycloak admin access**:
   - URL: http://localhost:8080/admin
   - Username: `admin`
   - Password: `admin`

3. **Test user created** (or use script below)

4. **Flask SAML app running** (included in docker-compose.yaml):
   - URL: http://localhost:5001
   - Port: 5001

---

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│ Web Browser (User)                                          │
│                                                             │
│  1. User visits Flask SAML app (http://localhost:5001)      │
│  2. Clicks "Login with Keycloak (SAML)"                     │
│  3. Redirected to Keycloak SAML endpoint                    │
│  4. Authenticates (username/password)                       │
│  5. Receives signed SAML Response assertion                 │
│  6. Posts assertion back to Flask app                       │
│  7. Flask validates signature and extracts user info        │
│  8. Flask creates user session                              │
│  9. Shows authenticated home page                           │
└─────────────────────────────────────────────────────────────┘

SAML 2.0 Components:

┌──────────────────────────────────────────────────────────────┐
│ Identity Provider (IdP) — Keycloak                           │
│                                                              │
│  • Issues signed SAML assertions                             │
│  • Publishes metadata at:                                    │
│    /realms/myorg/protocol/saml/descriptor                    │
│  • Contains certificate for signature verification           │
│  • Manages realm users and attributes                        │
└──────────────────────────────────────────────────────────────┘
                           ↓ SAML Assertion
                         (signed with IdP cert)
                           ↓
┌──────────────────────────────────────────────────────────────┐
│ Service Provider (SP) — Flask SAML App                       │
│                                                              │
│  • Accepts SAML assertions from IdP                          │
│  • Verifies IdP signature using public cert                  │
│  • Extracts user attributes                                  │
│  • Manages user sessions                                     │
│  • Publishes metadata at:                                    │
│    http://localhost:5001/saml/metadata.xml                   │
└──────────────────────────────────────────────────────────────┘
```

---

## SAML Client Setup

### Automated Setup (Recommended)

The easiest way using the provided import script:

```bash
cd /home/serafin/work/apps4tests/keycloak/flask-saml-app

# Run the import script
bash import-saml-client.sh
```

**What the script does:**
1. ✅ Authenticates with Keycloak (master realm)
2. ✅ Creates SAML client in `myorg` realm
3. ✅ Configures protocol mappers (email, firstName, familyName, username)
4. ✅ Sets up ACS (Assertion Consumer Service) URL
5. ✅ Configures valid redirect URIs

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

### Manual Setup (GUI Method)

If you prefer the Keycloak Admin Console:

#### Step 1: Access Admin Console

```
URL: http://localhost:8080/admin
Username: admin
Password: admin
```

#### Step 2: Create SAML Client

1. **Select realm**: Click dropdown → select `myorg`

2. **Go to Clients**:
   - Left sidebar → **Clients**

3. **Create client**:
   - Button → **Create client**
   - **Client type**: SAML
   - **Client ID**: `b3e7be83-59b6-4a02-a34d-c2298356f009` (or use UUID generator)
   - Next

4. **Configure SAML settings**:
   - **Root URL**: `http://localhost:5001`
   - **Valid redirect URIs**: `http://localhost:5001/acs`
   - **Admin URL**: (leave blank)
   - **Home URL**: (leave blank)
   - Next

5. **Review**:
   - Check settings match above
   - Click **Save**

#### Step 3: Configure Protocol Mappers

1. **Go to Client Scopes** tab (on client page)

2. **Add Protocol Mapper** (repeat for each):

   **Mapper 1: Email**
   - Name: `email`
   - Mapper Type: `User Attribute`
   - User Attribute: `email`
   - SAML Attribute name: `email`
   - SAML Attribute NameFormat: `Basic`
   - Save

   **Mapper 2: Given Name**
   - Name: `givenName`
   - Mapper Type: `User Attribute`
   - User Attribute: `firstName`
   - SAML Attribute name: `givenName`
   - Save

   **Mapper 3: Family Name**
   - Name: `familyName`
   - Mapper Type: `User Attribute`
   - User Attribute: `lastName`
   - SAML Attribute name: `familyName`
   - Save

   **Mapper 4: Username**
   - Name: `username`
   - Mapper Type: `User Attribute`
   - User Attribute: `username`
   - SAML Attribute name: `username`
   - Save

#### Step 4: Verify Client Settings

1. **Return to Clients** → select SAML client

2. **Settings tab**:
   - ✅ Name: `Flask SAML App`
   - ✅ Enabled: ON
   - ✅ Client authentication: OFF (unless using mutual TLS)
   - ✅ Standard flow enabled: ON
   - ✅ Root URL: `http://localhost:5001`

3. **Valid redirect URIs**:
   - ✅ `http://localhost:5001/acs`
   - ✅ `http://localhost:5001/callback`

---

## Metadata Exchange

### What is SAML Metadata?

SAML metadata is XML that describes an entity (IdP or SP):
- **IdP Metadata**: Contains Keycloak's public certificate and SAML endpoints
- **SP Metadata**: Contains Flask app's ACS URL and certificate (if mutual TLS)

### Keycloak Metadata (IdP)

**URL**: http://localhost:8080/realms/myorg/protocol/saml/descriptor

**Contains**:
- IdP entity ID: `http://localhost:8080/realms/myorg`
- Single Sign-On endpoint: `http://localhost:8080/realms/myorg/protocol/saml`
- Single Logout endpoint: (if SLO configured)
- Public certificate: Used to verify SAML assertions

**Download metadata**:
```bash
curl -s http://localhost:8080/realms/myorg/protocol/saml/descriptor > idp-metadata.xml
cat idp-metadata.xml
```

**Key info from metadata**:
```xml
<EntityDescriptor entityID="http://localhost:8080/realms/myorg">
  <IDPSSODescriptor ...>
    <KeyDescriptor use="signing">
      <KeyInfo>
        <X509Data>
          <X509Certificate>
            MIIBpDCCAQ0C... [public cert for signature verification]
          </X509Certificate>
```

### Flask SAML App Metadata (SP)

**URL**: http://localhost:5001/saml/metadata.xml

**Contains**:
- SP entity ID: `b3e7be83-59b6-4a02-a34d-c2298356f009`
- Assertion Consumer Service URL: `http://localhost:5001/acs`

**Download**:
```bash
curl -s http://localhost:5001/saml/metadata.xml > sp-metadata.xml
```

### How Metadata is Used

**For SAML Login**:
1. Flask app fetches IdP metadata from Keycloak
2. Extracts IdP certificate for signature verification
3. Extracts SAML SSO endpoint URL
4. Directs user to SSO endpoint to authenticate

**For Assertion Verification**:
1. Flask app receives signed SAML response from Keycloak
2. Uses IdP certificate (from metadata) to verify signature
3. If signature valid, assertion is authentic
4. Extracts user attributes from assertion

---

## User Attributes in SAML Assertions

### Standard SAML Attributes

When a user authenticates, Keycloak includes these in the SAML assertion:

```xml
<saml:Attribute Name="email" NameFormat="urn:oasis:names:tc:SAML:2.0:attrname-format:basic">
  <saml:AttributeValue>testuser@example.com</saml:AttributeValue>
</saml:Attribute>

<saml:Attribute Name="givenName" NameFormat="urn:oasis:names:tc:SAML:2.0:attrname-format:basic">
  <saml:AttributeValue>Test</saml:AttributeValue>
</saml:Attribute>

<saml:Attribute Name="familyName" NameFormat="urn:oasis:names:tc:SAML:2.0:attrname-format:basic">
  <saml:AttributeValue>User</saml:AttributeValue>
</saml:Attribute>

<saml:Attribute Name="username" NameFormat="urn:oasis:names:tc:SAML:2.0:attrname-format:basic">
  <saml:AttributeValue>testuser</saml:AttributeValue>
</saml:Attribute>
```

### Custom Attributes

To add custom attributes (e.g., department, employee_id):

1. **Add protocol mapper** in Keycloak client
2. **Map to Keycloak user attribute**
3. **Include in SAML response**
4. **Flask app extracts** from assertion

**Example**: Add department attribute

1. Go to SAML client → Client Scopes tab
2. Add Protocol Mapper:
   - Name: `department`
   - Mapper Type: `User Attribute`
   - User Attribute: `department`
   - SAML Attribute name: `department`
   - Save

3. Update user profile in Keycloak:
   - Admin Console → Users → Select user
   - Attributes tab → Add `department: Engineering`
   - Save

4. Next SAML login will include:
   ```xml
   <saml:Attribute Name="department">
     <saml:AttributeValue>Engineering</saml:AttributeValue>
   </saml:Attribute>
   ```

---

## Test User Creation

### Option 1: Via Admin Console

1. Admin Console → Select realm `myorg`
2. Left sidebar → **Users**
3. **Create user** button
4. Fill in:
   - **Username**: `testuser`
   - **Email**: `testuser@example.com`
   - **First name**: `Test`
   - **Last name**: `User`
   - **Enabled**: ON
5. Click **Create**
6. Go to **Credentials** tab
7. **Set password**:
   - **Password**: `Testuser123!`
   - **Temporary**: OFF
   - Click **Set Password**

### Option 2: Via API Script

```bash
#!/bin/bash

KEYCLOAK_URL="http://localhost:8080"
REALM="myorg"
ADMIN_USER="admin"
ADMIN_PASS="admin"

# Get admin token
TOKEN=$(curl -s -X POST \
  "$KEYCLOAK_URL/realms/master/protocol/openid-connect/token" \
  -d "client_id=admin-cli" \
  -d "username=$ADMIN_USER" \
  -d "password=$ADMIN_PASS" \
  -d "grant_type=password" | jq -r '.access_token')

if [ -z "$TOKEN" ]; then
  echo "Failed to get admin token"
  exit 1
fi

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
  }' | jq .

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
    "value": "Testuser123!",
    "temporary": false
  }' | jq .

echo "User created: testuser"
```

Save as `create-test-user.sh` and run:
```bash
bash create-test-user.sh
```

---

## Testing the SAML Login Flow

### Full End-to-End Test

**Step 1**: Verify Flask SAML app is running

```bash
curl -s http://localhost:5001 | grep -i saml
# Should return HTML with SAML login button
```

**Step 2**: Open app in browser

```
http://localhost:5001
```

**Step 3**: Click "Login with Keycloak (SAML)"

You should see the Keycloak login page.

**Step 4**: Enter credentials

```
Username: testuser
Password: Testuser123!
```

**Step 5**: Submit login

Keycloak processes the login and posts a SAML response back to Flask app.

**Step 6**: Verify successful login

Flask app should show:
- ✅ User name and email
- ✅ SAML attributes in JSON
- ✅ Logout button
- ✅ User info extracted from SAML assertion

### Automated Test

Run the comprehensive test suite:

```bash
cd /home/serafin/work/apps4tests/keycloak
./testme.sh
```

Look for: **Test 13: SAML Login Flow** — Full SAML authentication test

### Manual Verification

Check SAML response with browser dev tools:

1. Open browser DevTools (F12)
2. Go to Network tab
3. Click "Login with Keycloak (SAML)"
4. Find POST request to `http://localhost:5001/acs`
5. Look for `SAMLResponse` parameter (base64-encoded)
6. Decode and inspect SAML assertion structure

**SAMLResponse structure** (after base64 decode + decompression):
```xml
<samlp:Response ...>
  <saml:Assertion ...>
    <saml:Subject>
      <saml:NameID>testuser</saml:NameID>
    </saml:Subject>
    <saml:AuthnStatement ...>
      ...
    </saml:AuthnStatement>
    <saml:AttributeStatement>
      <saml:Attribute Name="email" ...>
        <saml:AttributeValue>testuser@example.com</saml:AttributeValue>
      </saml:Attribute>
      ...
    </saml:AttributeStatement>
  </saml:Assertion>
</samlp:Response>
```

---

## Troubleshooting

### "Invalid SAML Response"

**Causes**:
1. SAML client not properly configured in Keycloak
2. ACS URL mismatch (in Keycloak vs actual Flask callback)
3. Assertion signature verification failed
4. Assertion expired (too old)

**Fix**:
```bash
# 1. Verify SAML client is configured
curl -s http://localhost:8080/admin/realms/myorg/clients \
  -H "Authorization: Bearer $ADMIN_TOKEN" | jq '.[] | select(.clientId == "b3e7be83-59b6-4a02-a34d-c2298356f009")'

# 2. Check ACS URL matches exactly
# Keycloak: http://localhost:5001/acs
# Flask app config: SAML_ACS_URL=http://localhost:5001/acs

# 3. Verify Keycloak metadata is accessible
curl -s http://localhost:8080/realms/myorg/protocol/saml/descriptor | head -20

# 4. Check Flask app logs
docker compose logs saml-flask-app | grep -i "saml\|error"
```

### "Page not found" after clicking Login

**Cause**: Flask SAML app is not running or endpoint misconfigured

**Fix**:
```bash
# Check container status
docker compose ps | grep saml

# Check app logs
docker compose logs saml-flask-app

# Verify app is responding
curl -s http://localhost:5001

# Verify app can reach Keycloak metadata
docker compose exec saml-flask-app curl -s http://nginx:8080/realms/myorg/protocol/saml/descriptor
```

### "Signature verification failed"

**Cause**: Keycloak certificate mismatch or assertion tampered

**Fix**:
```bash
# Download IdP metadata
curl -s http://localhost:8080/realms/myorg/protocol/saml/descriptor > metadata.xml

# Extract certificate
grep -A 50 "X509Certificate" metadata.xml | head -3

# Verify certificate is valid
openssl x509 -in <(curl -s http://localhost:8080/realms/myorg/protocol/saml/descriptor | \
  grep -A 1 X509Certificate | tail -1 | base64 -d) -text -noout
```

### User attributes not appearing in Flask app

**Cause**: Protocol mappers not configured or user attributes missing

**Fix**:
```bash
# 1. Verify protocol mappers exist
curl -s http://localhost:8080/admin/realms/myorg/clients/YOUR_CLIENT_ID/protocol-mappers/protocol/saml \
  -H "Authorization: Bearer $ADMIN_TOKEN" | jq .

# 2. Verify user attributes exist
curl -s http://localhost:8080/admin/realms/myorg/users/USER_ID \
  -H "Authorization: Bearer $ADMIN_TOKEN" | jq '.[] | select(.username == "testuser")'

# 3. Check that attributes are in user profile
# Admin Console → Users → testuser → Attributes tab
```

### SAML assertion expired

**Cause**: Browser cached old assertion or time synchronization issue

**Fix**:
```bash
# 1. Clear browser cookies
# Dev Tools → Application → Cookies → Delete all

# 2. Verify server time
docker exec keycloak-1 date
docker exec keycloak-2 date
docker exec saml-flask-app date

# Should all match (within 1 second)

# 3. If time is off, resync
docker-compose restart
```

---

## SAML Logout

### Implemented Logout Flow

Flask app has a logout button that:
1. Clears Flask session
2. Optionally redirects to Keycloak SLO (Single Logout) endpoint

**Current behavior**:
- Session is cleared on app side
- User is logged out locally
- Optional: User can be redirected to Keycloak logout

### Manual SAML Logout (Future Enhancement)

To implement full SAML SLO (Single Logout):

1. Flask app generates SAML LogoutRequest
2. Posts to Keycloak SLO endpoint
3. Keycloak invalidates user session globally
4. User is logged out from all SAML apps

This is not currently implemented in the demo app.

---

## Files Reference

| File | Purpose |
|------|---------|
| `saml-client-import.json` | SAML client definition (for import) |
| `import-saml-client.sh` | Automated import script |
| `SAML_CLIENT_IMPORT.md` | Import guide (quick start) |
| `KEYCLOAK_SETUP.md` | Keycloak-specific setup steps |
| `app.py` | Flask SAML app implementation |
| `requirements.txt` | Python dependencies |
| `README.mdr` | Runbook for SAML app |
| (this file) | End-to-end setup and testing guide |

---

## Environment Variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `SAML_ENTITY_ID` | `b3e7be83-59b6-4a02-a34d-c2298356f009` | SAML client UUID (Keycloak) |
| `SAML_ACS_URL` | `http://localhost:5001/acs` | Assertion Consumer Service URL |
| `SAML_ISSUER_INTERNAL` | `http://nginx:8080/realms/myorg` | Internal IdP URL (for metadata fetch) |
| `SAML_ISSUER_PUBLIC` | `http://localhost:8080/realms/myorg` | Public IdP URL (for browser redirects) |
| `FLASK_SECRET` | `RandomSecret123ForSAMLApp` | Flask session secret |
| `FLASK_PORT` | `5001` | Port to listen on |

---

## References

- [SAML 2.0 Specification](https://en.wikipedia.org/wiki/SAML_2.0)
- [Keycloak SAML Protocol](https://www.keycloak.org/docs/latest/server_admin/#_saml)
- [python3-saml Library](https://github.com/onelogin/python3-saml)
- [OASIS SAML 2.0 Core](https://docs.oasis-open.org/security/saml/v2.0/saml-core-2.0-os.pdf)

---

## Support

For issues:
- **Keycloak setup**: See `/home/serafin/work/apps4tests/keycloak/README.mdr`
- **Flask OIDC app**: See `/home/serafin/work/apps4tests/keycloak/flask-app/README.md`
- **General HA setup**: See `/home/serafin/work/apps4tests/keycloak/README.mdr`
