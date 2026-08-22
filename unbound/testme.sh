#!/bin/bash
set -e

echo "=== Unbound DNS Resolver Smoke Tests ==="

# Check if Unbound service is running
echo "✓ Checking Unbound service status..."
if systemctl is-active --quiet unbound; then
    echo "  ✓ Unbound is running"
else
    echo "  ✗ Unbound is NOT running"
    exit 1
fi

# Test DNS resolution on localhost
echo "✓ Testing DNS resolution..."
if dig @localhost example.com +short | grep -q "^[0-9]\+\.[0-9]\+\.[0-9]\+\.[0-9]\+"; then
    echo "  ✓ DNS query successful (example.com resolved)"
else
    echo "  ✗ DNS query failed"
    exit 1
fi

# Test reverse DNS (optional)
echo "✓ Testing reverse DNS..."
if dig @localhost -x 8.8.8.8 +short | grep -q "dns"; then
    echo "  ✓ Reverse DNS query successful"
else
    echo "  ⚠ Reverse DNS may not be available (non-critical)"
fi

echo ""
echo "=== All tests passed ==="
