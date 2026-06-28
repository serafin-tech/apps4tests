#!/bin/bash
# Migrate Keycloak from H2 to MariaDB
# This script exports the existing H2 database and imports it into MariaDB

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "🔄 Keycloak H2 → MariaDB Migration"
echo "=================================="
echo ""

# Check if H2 database exists
if [ ! -f "./data/h2/keycloakdb.mv.db" ]; then
    echo "❌ H2 database not found at ./data/h2/keycloakdb.mv.db"
    echo "   Nothing to migrate. Start with fresh HA setup."
    exit 0
fi

echo "✅ Found H2 database ($(du -h ./data/h2/keycloakdb.mv.db | cut -f1))"
echo ""

# Backup H2 data
echo "📦 Backing up H2 data directory..."
if [ -d "./data.h2-backup" ]; then
    echo "   Backup already exists at ./data.h2-backup"
else
    cp -r ./data ./data.h2-backup
    echo "   ✅ Backup created at ./data.h2-backup"
fi
echo ""

# Start MariaDB temporarily for migration
echo "🚀 Starting MariaDB for migration..."
docker compose -f compose.yaml.ha up -d mariadb
echo ""

# Wait for MariaDB to be ready
echo "⏳ Waiting for MariaDB to be ready..."
for i in {1..30}; do
    if docker compose -f compose.yaml.ha exec -T mariadb healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1; then
        echo "   ✅ MariaDB is ready"
        break
    fi
    if [ $i -eq 30 ]; then
        echo "   ❌ MariaDB failed to start"
        docker compose -f compose.yaml.ha logs mariadb
        exit 1
    fi
    sleep 2
done
echo ""

# Export H2 database using temporary Keycloak container
echo "📤 Exporting H2 database..."
docker run --rm \
    -v "$PWD/data:/opt/keycloak/data" \
    -v "$PWD/migration:/migration" \
    --entrypoint /bin/bash \
    quay.io/keycloak/keycloak:26.5.6 \
    -c "
        /opt/keycloak/bin/kc.sh export \
            --dir /migration/export \
            --users realm_file \
            --realm myorg
    " 2>&1 | tee migration/export.log

if [ ! -f "./migration/export/myorg-realm.json" ]; then
    echo "❌ Export failed - realm file not found"
    echo "   Check migration/export.log for details"
    exit 1
fi
echo "   ✅ Realm exported to migration/export/"
echo ""

# Start Keycloak with MariaDB to trigger schema creation and import
echo "🔧 Starting Keycloak with MariaDB to create schema and import realm..."
docker compose -f compose.yaml.ha up -d keycloak-1
echo ""

echo "⏳ Waiting for Keycloak to initialize database schema..."
for i in {1..60}; do
    if docker compose -f compose.yaml.ha logs keycloak-1 2>&1 | grep -q "Running the server in development mode"; then
        echo "   ✅ Keycloak initialized"
        break
    fi
    if [ $i -eq 60 ]; then
        echo "   ⚠️  Timeout waiting for Keycloak, but proceeding..."
        break
    fi
    sleep 5
done
echo ""

# Stop Keycloak
echo "🛑 Stopping Keycloak..."
docker compose -f compose.yaml.ha stop keycloak-1
echo ""

# Check if realm was imported
echo "🔍 Verifying migration..."
REALM_COUNT=$(docker compose -f compose.yaml.ha exec -T mariadb \
    mysql -u keycloak -pkeycloak_pass keycloak -sN \
    -e "SELECT COUNT(*) FROM REALM WHERE NAME='myorg';" 2>/dev/null || echo "0")

if [ "$REALM_COUNT" -gt 0 ]; then
    echo "   ✅ Realm 'myorg' found in MariaDB"
else
    echo "   ⚠️  Realm 'myorg' not found - check if import worked"
fi

CLIENT_COUNT=$(docker compose -f compose.yaml.ha exec -T mariadb \
    mysql -u keycloak -pkeycloak_pass keycloak -sN \
    -e "SELECT COUNT(*) FROM CLIENT;" 2>/dev/null || echo "0")

echo "   📊 Database contains $CLIENT_COUNT clients"
echo ""

echo "✅ Migration completed!"
echo ""
echo "Next steps:"
echo "1. Start the full HA stack: docker compose -f compose.yaml.ha up -d"
echo "2. Wait for both Keycloak instances to be healthy"
echo "3. Access Keycloak via nginx: http://localhost:8080"
echo ""
echo "To rollback:"
echo "1. Stop HA stack: docker compose -f compose.yaml.ha down -v"
echo "2. Restore H2 data: rm -rf data && mv data.h2-backup data"
echo "3. Start old stack: docker compose up -d"
