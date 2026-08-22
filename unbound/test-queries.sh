#!/bin/bash
set -uo pipefail

echo "=== Unbound DNS Test Queries ==="
echo "Testing with source interfaces enp0s3 and enp0s8"
echo ""

DOMAINS=("dns.pl" "wencel.it" "serafin.tech" "test.local" "example.com" "dnssec-failed.org" "isc.org")
INTERFACES=("enp0s3" "enp0s8")

for iface in "${INTERFACES[@]}"; do
    iface_ip="$(ip -4 -o addr show dev "$iface" | awk '{print $4}' | cut -d/ -f1 | head -n1)"
    if [[ -z "${iface_ip}" ]]; then
        echo "Skipping ${iface}: no IPv4 address found"
        echo ""
        continue
    fi

    echo -e "\033[32m"
    echo "=================================================="
    echo "Interface: ${iface} (${iface_ip})"
    echo "=================================================="
    echo -e "\033[0m"

    for domain in "${DOMAINS[@]}"; do
        echo -e "\033[32m"
        echo "--------------------------------------------------"
        echo "Domain: ${domain}"
        echo "--------------------------------------------------"
        echo -e "\033[0m"

        dig -b "${iface_ip}" @"${iface_ip}" "${domain}" +dnssec +timeout=2 +tries=1 +noquestion
    done
done

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "All queries completed"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
