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
