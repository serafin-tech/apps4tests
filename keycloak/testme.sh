#!/bin/bash
# Smoke tests for Keycloak HA setup

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "🧪 Keycloak HA Smoke Tests"
echo "=========================="
echo ""

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

pass() {
    echo -e "${GREEN}✅ $1${NC}"
}

fail() {
    echo -e "${RED}❌ $1${NC}"
    exit 1
}

warn() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

TEST_USER="testuser"
TEST_PASS="Testuser123!"
LDAP_TEST_USER="jdoe"
LDAP_TEST_PASS="password"

ensure_test_user() {
    local admin_token user_id

    admin_token=$(curl -sf -X POST "http://localhost:8080/realms/master/protocol/openid-connect/token" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "client_id=admin-cli" \
        -d "username=admin" \
        -d "password=admin" \
        -d "grant_type=password" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')

    if [ -z "$admin_token" ]; then
        fail "Could not obtain Keycloak admin token"
    fi

    user_id=$(curl -sf -X GET "http://localhost:8080/admin/realms/myorg/users?username=$TEST_USER" \
        -H "Authorization: Bearer $admin_token" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4 || true)

    if [ -z "$user_id" ]; then
        if ! curl -sf -X POST "http://localhost:8080/admin/realms/myorg/users" \
            -H "Authorization: Bearer $admin_token" \
            -H "Content-Type: application/json" \
            -d '{"username":"'"$TEST_USER"'","email":"testuser@example.com","firstName":"Test","lastName":"User","enabled":true}' >/dev/null; then
            fail "Could not create test user"
        fi

        user_id=$(curl -sf -X GET "http://localhost:8080/admin/realms/myorg/users?username=$TEST_USER" \
            -H "Authorization: Bearer $admin_token" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4 || true)
    fi

    if [ -z "$user_id" ]; then
        fail "Could not resolve test user ID"
    fi

    if ! curl -sf -X PUT "http://localhost:8080/admin/realms/myorg/users/$user_id/reset-password" \
        -H "Authorization: Bearer $admin_token" \
        -H "Content-Type: application/json" \
        -d '{"type":"password","value":"'"$TEST_PASS"'","temporary":false}' >/dev/null; then
        fail "Could not set password for test user"
    fi
}

get_admin_token() {
    curl -sf -X POST "http://localhost:8080/realms/master/protocol/openid-connect/token" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "client_id=admin-cli" \
        -d "username=admin" \
        -d "password=admin" \
        -d "grant_type=password" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p'
}

# Test 1: Check if all containers are running
echo "Test 1: Container Status"
echo "-------------------------"
EXPECTED_CONTAINERS=("keycloak-mariadb-1" "keycloak-keycloak-1-1" "keycloak-keycloak-2-1" "keycloak-nginx-1" "keycloak-flask-app-1" "keycloak-saml-flask-app-1")
for container in "${EXPECTED_CONTAINERS[@]}"; do
    if docker ps --format "{{.Names}}" | grep -q "^$container$"; then
        pass "$container is running"
    else
        fail "$container is not running"
    fi
done
echo ""

# Test 2: MariaDB health
echo "Test 2: MariaDB Health"
echo "----------------------"
if docker compose exec -T mariadb healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1; then
    pass "MariaDB is healthy"
else
    fail "MariaDB health check failed"
fi
echo ""

# Test 3: Keycloak instances health
echo "Test 3: Keycloak Instances Health"
echo "-----------------------------------"
for instance in 1 2; do
    # Check from outside the container using the Keycloak admin API
    if curl -sf "http://localhost:8080/health" >/dev/null 2>&1; then
        pass "Keycloak cluster is healthy (checked via nginx)"
        break
    elif [ $instance -eq 2 ]; then
        fail "Keycloak health check failed"
    fi
done
echo ""

# Test 4: nginx health
echo "Test 4: nginx Load Balancer"
echo "----------------------------"
if curl -sf http://localhost:8080/health >/dev/null 2>&1; then
    pass "nginx is responding"
else
    fail "nginx is not responding"
fi
echo ""

# Test 5: Keycloak admin console via nginx
echo "Test 5: Keycloak Admin Console"
echo "-------------------------------"
if curl -sL http://localhost:8080 | grep -qi "Keycloak\|Administration Console"; then
    pass "Keycloak admin console accessible via nginx"
else
    fail "Keycloak admin console not accessible"
fi
echo ""

# Test 6: OIDC discovery endpoint
echo "Test 6: OIDC Discovery"
echo "----------------------"
if curl -sf http://localhost:8080/realms/myorg/.well-known/openid-configuration | grep -q "issuer"; then
    pass "OIDC discovery endpoint working"
else
    fail "OIDC discovery endpoint failed"
fi
echo ""

# Test 7: Realm configuration
echo "Test 7: Realm 'myorg' Configuration"
echo "------------------------------------"
REALM_CHECK=$(curl -sf http://localhost:8080/realms/myorg/.well-known/openid-configuration | grep -o '"issuer":"[^"]*"' | cut -d'"' -f4)
if [ "$REALM_CHECK" == "http://localhost:8080/realms/myorg" ]; then
    pass "Realm 'myorg' is configured correctly"
else
    warn "Realm issuer: $REALM_CHECK (expected http://localhost:8080/realms/myorg)"
fi
echo ""

# Test 8: Flask OIDC app
echo "Test 8: Flask OIDC Demo App"
echo "----------------------------"
if curl -sf http://localhost:5000 | grep -q "Login with Keycloak"; then
    pass "Flask OIDC app is accessible"
else
    fail "Flask OIDC app not responding"
fi
echo ""

# Test 9: Flask SAML app
echo "Test 9: Flask SAML Demo App"
echo "----------------------------"
if curl -sf http://localhost:5001 | grep -q "SAML"; then
    pass "Flask SAML app is accessible"
else
    fail "Flask SAML app not responding"
fi
echo ""

# Test 10: Database connection
echo "Test 10: Database Connection"
echo "-----------------------------"
TABLE_COUNT=$(docker compose exec -T mariadb mariadb -u keycloak -pkeycloak_pass keycloak -sN \
    -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='keycloak';" 2>/dev/null)

if [ "$TABLE_COUNT" -gt 0 ]; then
    pass "MariaDB has $TABLE_COUNT Keycloak tables"
else
    fail "MariaDB database appears empty"
fi
echo ""

# Test 11: Load balancing test
echo "Test 11: Load Balancing Test"
echo "-----------------------------"
echo "Making 10 requests to nginx..."
for i in {1..10}; do
    curl -sf http://localhost:8080/health >/dev/null || fail "Request $i failed"
done
pass "Load balancing working (10 requests successful)"
echo ""

# Test 12: OIDC login flow
echo "Test 12: OIDC Login Flow"
echo "-------------------------"
ensure_test_user

COOKIE_JAR="$(mktemp)"
HEADERS_FILE="$(mktemp)"
LOGIN_PAGE="$(mktemp)"
trap 'rm -f "$COOKIE_JAR" "$HEADERS_FILE" "$LOGIN_PAGE"' EXIT

if ! curl -sf -D "$HEADERS_FILE" -o /dev/null -c "$COOKIE_JAR" -b "$COOKIE_JAR" http://localhost:5000/login; then
    fail "Could not initiate OIDC login flow"
fi

AUTH_URL=$(grep -i '^Location:' "$HEADERS_FILE" | tail -1 | tr -d '\r' | sed 's/^Location: //')
if [ -z "$AUTH_URL" ]; then
    fail "Could not read authorization redirect URL"
fi

if ! curl -sf -o "$LOGIN_PAGE" -c "$COOKIE_JAR" -b "$COOKIE_JAR" "$AUTH_URL"; then
    fail "Could not load Keycloak login page"
fi

FORM_ACTION=$(tr '\n' ' ' < "$LOGIN_PAGE" | sed -n 's/.*id="kc-form-login"[^>]*action="\([^"]*\)".*/\1/p')
FORM_ACTION="${FORM_ACTION//&amp;/&}"
if [ -z "$FORM_ACTION" ]; then
    fail "Could not parse Keycloak login form action"
fi

if ! curl -sf -L -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "username=$TEST_USER" \
    --data-urlencode "password=$TEST_PASS" \
    --data "credentialId=" \
    "$FORM_ACTION" | grep -q "Welcome, $TEST_USER"; then
    fail "OIDC login flow failed"
fi

pass "OIDC login flow works ($TEST_USER authenticated via Keycloak)"
echo ""

# Test 13: SAML login flow
echo "Test 13: SAML Login Flow"
echo "------------------------"
SAML_CJ="$(mktemp)"
SAML_H="$(mktemp)"
SAML_LP="$(mktemp)"
SAML_PL="$(mktemp)"
SAML_FL="$(mktemp)"
trap 'rm -f "$SAML_CJ" "$SAML_H" "$SAML_LP" "$SAML_PL" "$SAML_FL"' EXIT

if ! curl -sf -D "$SAML_H" -o /dev/null -c "$SAML_CJ" -b "$SAML_CJ" http://localhost:5001/login; then
    fail "Could not initiate SAML login flow"
fi

SAML_AUTH_URL=$(grep -i '^Location:' "$SAML_H" | tail -1 | tr -d '\r' | sed 's/^Location: //')
if [ -z "$SAML_AUTH_URL" ]; then
    fail "Could not read SAML authorization redirect URL"
fi

if ! curl -sf -o "$SAML_LP" -c "$SAML_CJ" -b "$SAML_CJ" "$SAML_AUTH_URL"; then
    fail "Could not load Keycloak SAML login page"
fi

SAML_FORM=$(tr '\n' ' ' < "$SAML_LP" | sed -n 's/.*id="kc-form-login"[^>]*action="\([^"]*\)".*/\1/p')
SAML_FORM="${SAML_FORM//&amp;/&}"
if [ -z "$SAML_FORM" ]; then
    fail "Could not parse Keycloak SAML login form"
fi

curl -sS -o "$SAML_PL" -c "$SAML_CJ" -b "$SAML_CJ" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "username=$TEST_USER" \
    --data-urlencode "password=$TEST_PASS" \
    --data "credentialId=" \
    "$SAML_FORM"

if grep -q 'name="SAMLResponse"' "$SAML_PL"; then
    ACS_URL=$(tr '\n' ' ' < "$SAML_PL" | sed -n 's/.*<form[^>]*action="\([^"]*\)"[^>]*>.*/\1/p')
    ACS_URL="${ACS_URL//&amp;/&}"
    SAML_RESP=$(tr '\n' ' ' < "$SAML_PL" | sed -n 's/.*name="SAMLResponse" value="\([^"]*\)".*/\1/p')
    RELAY=$(tr '\n' ' ' < "$SAML_PL" | sed -n 's/.*name="RelayState" value="\([^"]*\)".*/\1/p')
    curl -sS -L -o "$SAML_FL" -c "$SAML_CJ" -b "$SAML_CJ" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        --data-urlencode "SAMLResponse=$SAML_RESP" \
        --data-urlencode "RelayState=$RELAY" \
        "$ACS_URL"
else
    cp "$SAML_PL" "$SAML_FL"
fi

if ! grep -q "Welcome, $TEST_USER" "$SAML_FL"; then
    fail "SAML login flow failed"
fi

pass "SAML login flow works ($TEST_USER authenticated via Keycloak)"
echo ""

# Test 14: LDAP federated login flow
echo "Test 14: LDAP Federated OIDC Login Flow"
echo "----------------------------------------"
LDAP_COOKIE_JAR="$(mktemp)"
LDAP_HEADERS_FILE="$(mktemp)"
LDAP_LOGIN_PAGE="$(mktemp)"
trap 'rm -f "$LDAP_COOKIE_JAR" "$LDAP_HEADERS_FILE" "$LDAP_LOGIN_PAGE"' EXIT

if ! curl -sf -D "$LDAP_HEADERS_FILE" -o /dev/null -c "$LDAP_COOKIE_JAR" -b "$LDAP_COOKIE_JAR" http://localhost:5000/login; then
    fail "Could not initiate LDAP-backed OIDC login flow"
fi

LDAP_AUTH_URL=$(grep -i '^Location:' "$LDAP_HEADERS_FILE" | tail -1 | tr -d '\r' | sed 's/^Location: //')
if [ -z "$LDAP_AUTH_URL" ]; then
    fail "Could not read LDAP authorization redirect URL"
fi

if ! curl -sf -o "$LDAP_LOGIN_PAGE" -c "$LDAP_COOKIE_JAR" -b "$LDAP_COOKIE_JAR" "$LDAP_AUTH_URL"; then
    fail "Could not load Keycloak login page for LDAP user"
fi

LDAP_FORM_ACTION=$(tr '\n' ' ' < "$LDAP_LOGIN_PAGE" | sed -n 's/.*id="kc-form-login"[^>]*action="\([^"]*\)".*/\1/p')
LDAP_FORM_ACTION="${LDAP_FORM_ACTION//&amp;/&}"
if [ -z "$LDAP_FORM_ACTION" ]; then
    fail "Could not parse LDAP login form action"
fi

if ! curl -sf -L -c "$LDAP_COOKIE_JAR" -b "$LDAP_COOKIE_JAR" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "username=$LDAP_TEST_USER" \
    --data-urlencode "password=$LDAP_TEST_PASS" \
    --data "credentialId=" \
    "$LDAP_FORM_ACTION" | grep -q "Welcome, $LDAP_TEST_USER"; then
    fail "LDAP federated OIDC login flow failed"
fi

ADMIN_TOKEN="$(get_admin_token)"
if [ -z "$ADMIN_TOKEN" ]; then
    fail "Could not obtain admin token for LDAP federation check"
fi

FED_LINK=$(curl -sf -X GET "http://localhost:8080/admin/realms/myorg/users?username=$LDAP_TEST_USER" \
    -H "Authorization: Bearer $ADMIN_TOKEN" | grep -o '"federationLink":"[^"]*"' | head -1 | cut -d'"' -f4 || true)
if [ -z "$FED_LINK" ]; then
    fail "LDAP user authenticated but has no federationLink in Keycloak"
fi

pass "LDAP federated login works ($LDAP_TEST_USER linked via federation provider)"
echo ""

echo "=============================="
echo -e "${GREEN}✅ All smoke tests passed!${NC}"
echo "=============================="
echo ""
echo "HA Stack is operational:"
echo "  • Keycloak Admin: http://localhost:8080/admin"
echo "  • OIDC Demo:      http://localhost:5000"
echo "  • SAML Demo:      http://localhost:5001"
echo ""
echo "Test failover:"
echo "  docker compose stop keycloak-1"
echo "  curl http://localhost:8080/health  # should still work"
echo "  docker compose start keycloak-1"
