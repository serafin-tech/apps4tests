# Keycloak SAML Client Setup

## Quick Status Check

✅ **SAML client is already configured and imported in Keycloak**

The client import has been completed with:
- **Client ID:** `b3e7be83-59b6-4a02-a34d-c2298356f009`
- **Name:** Flask SAML App
- **Status:** Ready for SAML authentication

## Client Configuration Summary

### Basic Settings
- **Client Protocol:** SAML 2.0
- **Entity ID:** `b3e7be83-59b6-4a02-a34d-c2298356f009`
- **Root URL:** `http://localhost:5001`
- **Valid Redirect URIs:** `http://localhost:5001/acs`

### SAML Settings
- **Force POST binding:** Enabled (`saml.force.post.binding=true`)
- **Client signature required:** Disabled (`saml.client.signature=false`)
  - Flask app does not sign SAML AuthNRequests
- **Server signature:** Enabled (`saml.server.signature=true`)
  - Keycloak signs SAML Responses with realm certificate
- **Want assertions signed:** Enabled (`saml.want.assertions.signed=true`)

### Protocol Mappers
Four user attribute mappers automatically configured:

| Mapper Name | User Attribute | SAML Attribute |
|-------------|----------------|----------------|
| email | email | email |
| givenName | firstName | givenName |
| familyName | lastName | familyName |
| username | username | username |

## SAML Authentication Flow

### 1. User Clicks "Login with Keycloak (SAML)"

**Flask App** (`http://localhost:5001/login`)
```
1. Generates SAML AuthNRequest with entityId: b3e7be83-59b6-4a02-a34d-c2298356f009
2. Uses HTTP-POST binding to send to Keycloak
3. Redirects to Keycloak SSO endpoint: /protocol/saml
```

### 2. Keycloak Displays Login Page

**Keycloak** (`http://localhost:8080`)
```
1. Receives unsigned AuthNRequest
2. Validates entityId matches registered client
3. Displays login page: "Sign in to myorg"
```

### 3. User Enters Credentials

**User enters:** testuser / testuser123

### 4. Keycloak Issues SAML Response

**Keycloak generates:**
- SAML Assertion with user attributes:
  - NameID (identifier): testuser
  - email: testuser@example.com
  - givenName: Test
  - familyName: User
  - username: testuser
- Server signature (using realm certificate)
- HTTP-POST binding to ACS endpoint

### 5. Flask App Processes SAML Response

**Flask App** (`http://localhost:5001/acs`)
```
1. Receives SAML Response via POST
2. Validates server signature using Keycloak certificate
3. Extracts user attributes from assertion
4. Creates Flask session with user data
5. Redirects to home page with authenticated user
```

### 6. User Logged In

**Home page displays:**
- User name and email
- SAML session information
- Raw SAML attributes

## Troubleshooting

### Error: "Invalid requester"
**Cause:** Keycloak's SAML signature validation expects signed AuthNRequest

**Solution:** (Already applied) Disable client signature requirement:
```bash
curl -X PUT http://localhost:8080/admin/realms/myorg/clients/{CLIENT_ID} \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"attributes": {"saml.client.signature": "false"}}'
```

### Error: "Invalid SAML Response"
**Causes:**
- Keycloak certificate not fetched correctly
- SAML Response signature validation failed
- Assertion tampered with

**Solution:**
1. Verify Flask app can access Keycloak metadata: `curl http://localhost:8080/realms/myorg/protocol/saml/descriptor`
2. Check Flask app logs: `docker compose -f compose-saml.yaml logs saml-flask-app`
3. Verify certificate extraction: Look for certificate in app output

### Error: "User attributes not found"
**Cause:** Protocol mappers not configured in Keycloak

**Solution:** Verify mappers exist:
```bash
TOKEN=$(curl -s -X POST http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=admin" \
  -d "grant_type=password" | jq -r '.access_token')

curl -X GET http://localhost:8080/admin/realms/myorg/clients/{CLIENT_ID}/protocol-mappers/models \
  -H "Authorization: Bearer $TOKEN" | jq '.[] | {name, protocolMapper}'
```

## Test User

**Username:** testuser  
**Password:** testuser123  
**Email:** testuser@example.com (can be updated)  
**First Name:** Test  
**Last Name:** User

### Update User Email

If email is null, update it:
```bash
TOKEN=$(curl -s -X POST http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=admin" \
  -d "grant_type=password" | jq -r '.access_token')

USER_ID=$(curl -s -X GET http://localhost:8080/admin/realms/myorg/users?username=testuser \
  -H "Authorization: Bearer $TOKEN" | jq -r '.[0].id')

curl -X PUT http://localhost:8080/admin/realms/myorg/users/$USER_ID \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"email": "testuser@example.com"}'
```

## Testing SAML Flow

1. **Start services:**
   ```bash
   docker compose up -d
   docker compose -f compose-saml.yaml up -d
   ```

2. **Open Flask app:** http://localhost:5001

3. **Click "Login with Keycloak (SAML)"**

4. **Sign in with:** testuser / testuser123

5. **Verify user data displays:**
   - Email: testuser@example.com
   - Name: Test User
   - Username: testuser
   - SAML session attributes

## SAML Metadata

**Service Provider metadata:** http://localhost:5001/metadata

Contains:
- SP entity ID
- Assertion Consumer Service URL (ACS)
- Single Logout Service URL
- NameID formats
- Valid certificate placeholder (unsigned for dev)

**Identity Provider metadata:** http://localhost:8080/realms/myorg/protocol/saml/descriptor

Contains:
- IdP entity ID
- SSO Service endpoint
- Single Logout endpoint
- X509 signing certificate
- NameID formats supported

## References

- OneLogin SAML 2.0 Documentation: https://python3-saml.readthedocs.io/
- Keycloak SAML Documentation: https://www.keycloak.org/docs/latest/server_admin/#saml-2-0-identity-providers
