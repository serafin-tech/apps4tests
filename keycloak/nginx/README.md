# nginx Load Balancer Configuration

This document explains the nginx reverse proxy configuration for Keycloak HA setup.

## Overview

nginx acts as the single entry point for all Keycloak traffic, providing:
- **Load balancing** across 2 Keycloak instances
- **Sticky sessions** (IP hash) to preserve session affinity
- **Health checks** to detect and skip failed backends
- **SSL/TLS termination** (optional, for HTTPS)
- **Long-running request support** (extended timeouts for admin operations)
- **WebSocket support** for admin console real-time features

## Location

**File**: `/home/serafin/work/apps4tests/keycloak/nginx/nginx.conf`

**Container**: `keycloak-nginx-1` in Docker Compose

**Listen Port**: 8080 (exposed to localhost)

---

## Configuration Breakdown

### 1. Upstream Backend Definition

```nginx
upstream keycloak_backend {
    ip_hash;  # ← STICKY SESSIONS
    
    server keycloak-1:8081 max_fails=3 fail_timeout=30s;
    server keycloak-2:8082 max_fails=3 fail_timeout=30s;
}
```

**Key Points:**

- **`ip_hash`**: Routes based on client IP address hash
  - Ensures same client always goes to same backend
  - Required for session affinity during OIDC/SAML flows
  - Without this, session tokens could be routed to different instances

- **`max_fails=3`**: Mark backend as down after 3 failed health checks

- **`fail_timeout=30s`**: Consider backend down for 30 seconds after failure
  - During this window, nginx skips this backend
  - After 30s, nginx tries again

- **Port mapping**:
  - `keycloak-1:8081` — Keycloak instance 1 (internal Docker DNS)
  - `keycloak-2:8082` — Keycloak instance 2 (internal Docker DNS)

### 2. Proxy Timeouts

```nginx
proxy_connect_timeout 300s;  # Connection setup timeout
proxy_send_timeout 300s;     # Data transmission timeout
proxy_read_timeout 300s;     # Response reading timeout
send_timeout 300s;           # Response sending timeout
```

**Why 300s (5 minutes)?**

- Keycloak admin operations (bulk user imports, realm exports) are slow
- Default nginx timeout (60s) would cause premature connection closes
- 5 minutes provides enough time for heavy operations without hanging indefinitely

### 3. Buffer Settings

```nginx
proxy_buffer_size 128k;       # Buffer for response headers
proxy_buffers 4 256k;         # 4 buffers of 256KB each
proxy_busy_buffers_size 256k; # Keep sending while buffering
```

**Purpose:**

- Keycloak can return large responses (especially with many users/realms)
- Default small buffers would cause partial response errors
- These settings handle multi-MB realm imports and token responses

### 4. Health Check Endpoint

```nginx
location /health {
    access_log off;           # Don't log health checks (noise)
    return 200 "nginx healthy\n";
    add_header Content-Type text/plain;
}
```

**Usage:**

```bash
curl http://localhost:8080/health
# Output: nginx healthy
```

This endpoint is checked by:
- Docker Compose healthcheck
- Load testing scripts
- Monitoring systems

### 5. Proxy Headers (Critical for Keycloak)

```nginx
proxy_set_header Host $host;
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto $scheme;
proxy_set_header X-Forwarded-Port $server_port;
```

**Why these matter:**

| Header | Purpose | Keycloak Uses For |
|--------|---------|-------------------|
| `Host` | Original request hostname | Hostname validation, redirect URLs |
| `X-Real-IP` | Client's real IP (before proxy) | Access logs, IP-based rules |
| `X-Forwarded-For` | Chain of IPs (client → proxies) | Audit logs, rate limiting |
| `X-Forwarded-Proto` | Original scheme (http/https) | Redirect URL generation (must match original) |
| `X-Forwarded-Port` | Original port | URL reconstruction |

**Keycloak Configuration** (in compose.yaml):
```yaml
KC_PROXY_HEADERS: "xforwarded"  # ← Tells Keycloak to trust these headers
```

Without this, Keycloak would see nginx's internal IP/port instead of client's.

### 6. WebSocket Support

```nginx
proxy_http_version 1.1;          # Required for WebSocket
proxy_set_header Upgrade $http_upgrade;
proxy_set_header Connection "upgrade";
```

**Purpose:**

- Keycloak admin console uses WebSockets for real-time updates
- `Upgrade` header tells server to switch protocols
- `Connection: upgrade` initiates the protocol switch

### 7. Access Log Format

```nginx
log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                '$status $body_bytes_sent "$http_referer" '
                '"$http_user_agent" "$http_x_forwarded_for" '
                'backend=$upstream_addr';  # ← Shows which backend handled request
```

**Example log entry:**
```
192.168.1.100 - - [30/Jun/2026 21:00:00] "GET /realms/myorg HTTP/1.1" 
200 1024 "-" "curl/7.68.0" "-" backend=keycloak-1:8081
```

The `backend=$upstream_addr` field shows load distribution:
- Check if requests are spreading across both instances
- Verify sticky sessions are working (same client goes to same backend)

---

## Testing Load Balancing

### 1. Check Sticky Sessions

Requests from the same IP should go to the same backend:

```bash
# Make 5 requests in a loop
for i in {1..5}; do
  curl -s http://localhost:8080/health
done

# Check logs to see which backend handled each request
docker compose logs nginx | grep "backend=" | tail -5
```

**Expected output:**
```
backend=keycloak-1:8081
backend=keycloak-1:8081
backend=keycloak-1:8081
backend=keycloak-1:8081
backend=keycloak-1:8081
```

All from same backend due to IP hash.

### 2. Verify Load Distribution (multiple clients)

Simulate different clients by changing source IP:

```bash
# Container 1 makes requests
docker compose exec -T keycloak-1 curl -s http://nginx:8080/health

# Container 2 makes requests
docker compose exec -T keycloak-2 curl -s http://nginx:8080/health

# Check logs
docker compose logs nginx | grep "backend=" | tail -10
```

### 3. Test Failover

Stop one instance and verify traffic reroutes:

```bash
# Stop keycloak-1
docker compose stop keycloak-1

# Requests should now go to keycloak-2
curl http://localhost:8080/health

# Check logs
docker compose logs nginx | tail -20

# Restart
docker compose start keycloak-1
```

---

## Health Checks

### nginx Health Checks Configuration

nginx monitors backend health via:
- **Passively**: Counts failed requests (3 failures = mark down)
- **Active (via Keycloak)**: Relies on Keycloak's health endpoint

### Backend Health Status

Check current backend status:

```bash
# No direct way via nginx, but docker-compose can show container status
docker compose ps

# Manually verify each backend is responding
curl http://localhost:8081/health  # keycloak-1 (direct, not via nginx)
curl http://localhost:8082/health  # keycloak-2 (direct, not via nginx)
```

### Expected Responses

**Healthy**:
```bash
$ curl -I http://localhost:8081/health
HTTP/1.1 200 OK
```

**Unhealthy/Down**:
```bash
$ curl -I http://localhost:8081/health
curl: (7) Failed to connect to localhost port 8081: Connection refused
```

---

## Performance Tuning

### Buffer Size Tuning

If seeing "upstream sent too big header" errors:

```bash
# Current: 128k headers, 4x256k buffers
# Increase if needed:
proxy_buffer_size 256k;
proxy_buffers 8 512k;
```

Then reload nginx:
```bash
docker compose exec nginx nginx -s reload
```

### Timeout Tuning

If seeing timeout errors during bulk operations:

```bash
# Current: 300s (5 min)
# Increase for very large imports/exports:
proxy_connect_timeout 600s;
proxy_send_timeout 600s;
proxy_read_timeout 600s;
send_timeout 600s;
```

Then reload nginx.

### Connection Pool

nginx maintains connections to backends:
```nginx
keepalive_timeout 65;  # TCP keep-alive on proxy connections
```

Reuse connections to Keycloak for better performance.

---

## HTTPS Configuration (Optional)

To enable HTTPS termination:

```nginx
# Add SSL listen
listen 8443 ssl http2;

# Certificate paths (mount via docker-compose.override.yaml)
ssl_certificate /etc/nginx/certs/server.crt;
ssl_certificate_key /etc/nginx/certs/server.key;

# SSL settings
ssl_protocols TLSv1.2 TLSv1.3;
ssl_ciphers HIGH:!aNULL:!MD5;

# HTTP to HTTPS redirect
server {
    listen 8080;
    server_name _;
    return 301 https://$host:8443$request_uri;
}
```

See Keycloak README for full HTTPS setup instructions.

---

## Monitoring

### Key Metrics to Monitor

1. **Request Rate**: `curl_throughput`
2. **Backend Availability**: Count of healthy/unhealthy backends
3. **Response Times**: Histogram of proxy latencies
4. **Cache Hit Rate**: (if caching added)
5. **Connection Pool Usage**: Open connections to backends

### Log Analysis

```bash
# Count requests per backend
docker compose logs nginx | grep "backend=" | cut -d= -f2 | sort | uniq -c

# Find slow requests (>1 second)
docker compose logs nginx | awk '$NF ~ /^[0-9]+$/ && $NF > 1000 { print }'

# Track 5xx errors from backends
docker compose logs nginx | grep " 5[0-9][0-9] "
```

---

## Troubleshooting

### 502 Bad Gateway

**Cause**: Backend is down or unreachable

**Fix**:
```bash
# Check backend status
docker compose ps

# Check backend directly
docker compose exec -T nginx curl -v http://keycloak-1:8081/health
```

### 504 Gateway Timeout

**Cause**: Request exceeded `proxy_read_timeout`

**Fix**:
```bash
# Increase timeout
# Edit nginx.conf and increase proxy_read_timeout
docker compose exec nginx nginx -s reload
```

### Connection Refused

**Cause**: nginx container cannot reach Keycloak containers

**Fix**:
```bash
# Verify network
docker network inspect keycloak_keycloak-net

# Verify service names resolve
docker compose exec nginx nslookup keycloak-1
```

### All Traffic Goes to One Backend

**Cause**: IP hash is deterministic based on client IP
- Same client always goes to same backend (expected for sticky sessions)
- Different clients should distribute across backends

**Check**:
```bash
# From different containers
docker compose exec -T keycloak-1 curl http://nginx:8080/health
docker compose exec -T mariadb curl http://nginx:8080/health

# Should see different backends in logs
```

---

## References

- [nginx Upstream Documentation](https://nginx.org/en/docs/http/ngx_http_upstream_module.html)
- [nginx Proxy Configuration](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
- [nginx Load Balancing Methods](https://nginx.org/en/docs/http/load_balancing.html)
- [Keycloak Behind Proxy](https://www.keycloak.org/docs/latest/guides/#_reverse-proxy)

## Files

- **nginx/nginx.conf**: This configuration file
- **compose.yaml**: nginx service definition (volume mount, port mapping)
- **README.mdr**: Main Keycloak HA documentation
