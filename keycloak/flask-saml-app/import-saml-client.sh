#!/bin/bash
# Import SAML client into Keycloak via REST API

set -e

KEYCLOAK_URL="http://localhost:8080"
REALM="myorg"
ADMIN_USER="${KEYCLOAK_ADMIN:-admin}"
ADMIN_PASS="${KEYCLOAK_ADMIN_PASSWORD:-admin}"

echo "🔑 Authenticating with Keycloak..."
TOKEN=$(curl -s -X POST \
  "$KEYCLOAK_URL/realms/master/protocol/openid-connect/token" \
  -d "client_id=admin-cli" \
  -d "username=$ADMIN_USER" \
  -d "password=$ADMIN_PASS" \
  -d "grant_type=password" | jq -r '.access_token')

if [ -z "$TOKEN" ] || [ "$TOKEN" = "null" ]; then
  echo "❌ Authentication failed. Check Keycloak credentials."
  exit 1
fi

echo "✅ Authenticated"

echo "📦 Importing SAML client..."
RESPONSE=$(curl -s -X POST \
  "$KEYCLOAK_URL/admin/realms/$REALM/clients" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d @saml-client-import.json)

CLIENT_ID=$(echo "$RESPONSE" | jq -r '.id // empty')

if [ -z "$CLIENT_ID" ]; then
  echo "❌ Import failed"
  echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"
  exit 1
fi

echo "✅ SAML client imported successfully!"
echo "   Client ID: $CLIENT_ID"
echo ""
echo "Next steps:"
echo "1. Create a test user in Keycloak"
echo "2. Visit http://localhost:5001"
echo "3. Click 'Login with Keycloak (SAML)'"
echo "4. Sign in with test user credentials"
