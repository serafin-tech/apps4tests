#!/bin/bash
set -e

# Terraform Apply Script for Keycloak
# This script waits for Keycloak to be healthy, then applies Terraform configuration

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
MAX_WAIT=300
WAIT_INTERVAL=5
ELAPSED=0

echo "🔄 Waiting for Keycloak to be ready at $KEYCLOAK_URL..."

while [ $ELAPSED -lt $MAX_WAIT ]; do
  if curl -sf "$KEYCLOAK_URL/realms/master" > /dev/null 2>&1; then
    echo "✅ Keycloak is ready"
    break
  fi
  echo "⏳ Waiting... ($ELAPSED/$MAX_WAIT seconds)"
  sleep $WAIT_INTERVAL
  ELAPSED=$((ELAPSED + WAIT_INTERVAL))
done

if [ $ELAPSED -ge $MAX_WAIT ]; then
  echo "❌ Timeout waiting for Keycloak"
  exit 1
fi

# Change to terraform directory
cd "$(dirname "$0")/../terraform" || exit 1

echo ""
echo "📋 Initializing Terraform..."
terraform init

echo ""
echo "🔍 Validating Terraform configuration..."
terraform validate

echo ""
echo "📊 Planning Terraform changes..."
terraform plan -out=tfplan

echo ""
echo "🚀 Applying Terraform configuration..."
terraform apply tfplan

echo ""
echo "✅ Terraform apply completed successfully"
echo ""
echo "📍 Key outputs:"
terraform output -raw realm_id 2>/dev/null && echo ""
terraform output -raw oidc_discovery_url 2>/dev/null && echo ""
echo ""
echo "🔗 Admin Console: http://localhost:8080/admin"
echo "🔑 OIDC Discovery: $(terraform output -raw oidc_discovery_url 2>/dev/null || echo 'http://localhost:8080/realms/myorg/.well-known/openid-configuration')"
