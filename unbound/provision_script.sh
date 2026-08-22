#!/bin/bash
set -e

export DEBIAN_FRONTEND=noninteractive
export TZ=Europe/Warsaw

# Update system
apt-get update
apt-get install -yq unbound curl

# Configure timezone
timedatectl set-timezone Europe/Warsaw

# Prepare dedicated Unbound log location
mkdir -p /var/log/unbound
touch /var/log/unbound/unbound.log
chown unbound:unbound /var/log/unbound /var/log/unbound/unbound.log
chmod 750 /var/log/unbound
chmod 640 /var/log/unbound/unbound.log

# Configure Unbound for recursive resolution
cat > /etc/unbound/unbound.conf.d/recursive.conf <<EOF
server:
    interface: 0.0.0.0
    interface: ::0
    access-control: 0.0.0.0/0 allow
    access-control: ::/0 allow
    verbosity: 1
    use-syslog: no
    logfile: "/var/log/unbound/unbound.log"
    log-time-ascii: yes
    log-queries: yes
    log-replies: yes
EOF

# restricted view configuration
cat > /etc/unbound/unbound.conf.d/restricted-view.conf <<EOF
server:
    access-control-view: 172.16.0.0/24 restricted-view

view:
    name: "restricted-view"

    view-first: no

    local-zone: "." refuse

    # Permit resolution only within this zone.
    #
    # Choose one of the following approaches:

    local-zone: "serafin.tech." transparent

    local-zone: "example.com." static
    local-data: "example.com. IN A 203.0.113.10"
    local-data: "www.example.com. IN A 203.0.113.10"
EOF


# Start and enable Unbound
systemctl enable unbound
systemctl restart unbound

echo "✓ Unbound DNS resolver installed and configured"
