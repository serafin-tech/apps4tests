# Flask OIDC Demo Application

A production-like Flask web application demonstrating OAuth2 / OpenID Connect (OIDC) authentication with Keycloak using the Authorization Code flow with PKCE (Proof Key for Code Exchange).

## Overview

This app showcases:
- **OAuth2 Authorization Code Flow** with PKCE for enhanced security
- **ID Token validation** and user info extraction
- **Access Token management** (including refresh token rotation)
- **Session-based authentication** persisted in Flask session
- **Multi-instance load balancing** via nginx (sticky sessions)

## Architecture

```
Browser (http://localhost:5000)
    ↓
Flask OIDC App
    ↓
nginx (port 8080) ← load balanced
    ↓
    ├── Keycloak-1 (port 8081)
    └── Keycloak-2 (port 8082)
```

## Prerequisites

- Docker & Docker Compose (Keycloak HA stack must be running)
- Python 3.12+ (for local development without Docker)

## Quick Start

### With Docker Compose (recommended)

The Flask OIDC app is automatically started with the main stack:

```bash
cd /home/serafin/work/apps4tests/keycloak
docker compose up -d --build
```

Then open: **http://localhost:5000**

### Local Development (without Docker)

```bash
# 1. Install dependencies
pip install -r requirements.txt

# 2. Configure environment
export OAUTH2_CLIENT_ID="test_web_app"
export OAUTH2_CLIENT_SECRET="FXv2ugPyXsF2hN46EoAL3bmvx5MiUdHf"
export OAUTH2_ISSUER_INTERNAL="http://localhost:8080/realms/myorg"  # For internal discovery
export OAUTH2_ISSUER_PUBLIC="http://localhost:8080/realms/myorg"    # For browser redirects
export FLASK_SECRET="your-random-secret-here"

# 3. Run the app
python app.py
```

The app will listen on **http://localhost:5000**

## Configuration

### Environment Variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `OAUTH2_CLIENT_ID` | `test_web_app` | OIDC client ID in Keycloak realm `myorg` |
| `OAUTH2_CLIENT_SECRET` | `FXv2ugPyXsF2hN46EoAL3bmvx5MiUdHf` | OIDC client secret (⚠️ store in secrets, not code) |
| `OAUTH2_ISSUER_INTERNAL` | `http://nginx:8080/realms/myorg` | Internal issuer URL (used for .well-known discovery from app) |
| `OAUTH2_ISSUER_PUBLIC` | `http://localhost:8080/realms/myorg` | Public issuer URL (used for browser redirects) |
| `FLASK_SECRET` | `ALongRandomlyGeneratedString` | Flask session secret key |
| `FLASK_PORT` | `5000` | Port to listen on |

**IMPORTANT**: 
- `OAUTH2_ISSUER_INTERNAL` is used by the Flask app (in container) to fetch Keycloak's discovery document
- `OAUTH2_ISSUER_PUBLIC` is used by the browser to redirect to Keycloak's login page
- In production, both should point to the same external URL with valid TLS

## Usage

### 1. Login Flow

1. Open http://localhost:5000 in browser
2. Click **"Login with Keycloak"** button
3. Browser redirects to Keycloak login page (via nginx)
4. Enter test user credentials
5. Keycloak redirects back to app with authorization code
6. Flask app exchanges code for tokens (backend)
7. User session is created with ID token and access token

### 2. View Session

After login, the home page displays:
- **User Info**: extracted from ID token (name, email, etc.)
- **Token Details**: ID token claims (iss, sub, aud, exp)
- **Session Data**: raw JSON from Flask session
- **Logout**: clear session and redirect to Keycloak logout

### 3. Token Refresh

Access tokens expire; Keycloak may issue a refresh token for automatic renewal:
- Refresh tokens are stored in Flask session
- Token refresh is handled transparently on demand

## Testing

### Test OIDC Login Flow

```bash
# From keycloak/ directory
./testme.sh
```

Look for: **Test 12: OIDC Login Flow** — verifies end-to-end authentication

### Manual Testing

```bash
# 1. Create test user in Keycloak
curl -X POST http://localhost:8080/admin/realms/myorg/users \
  -H "Authorization: Bearer $(curl -s -X POST http://localhost:8080/realms/master/protocol/openid-connect/token \
    -d 'client_id=admin-cli' -d 'username=admin' -d 'password=admin' -d 'grant_type=password' | jq -r '.access_token')" \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "email": "testuser@example.com",
    "firstName": "Test",
    "lastName": "User",
    "enabled": true
  }'

# 2. Set password
# (See Keycloak README for full instructions)

# 3. Visit app
curl -L -c cookies.txt http://localhost:5000/login
```

### Verify OIDC Discovery

```bash
# Check that Keycloak's OIDC discovery document is accessible
curl -s http://localhost:8080/realms/myorg/.well-known/openid-configuration | jq .
```

## Architecture Details

### OAuth2 Flow (Authorization Code + PKCE)

```
User                Flask App          Keycloak
  │                   │                    │
  │─(1) Click Login──►│                    │
  │                   │─(2) Authorize──────►│
  │◄──────────────────┼─(3) Redirect──(+code)
  │─(4) Submit Creds─►│                    │
  │                   │─(5) Token Request─►│
  │                   │◄─(6) Tokens────────│
  │                   │                    │
  │◄─(7) Session Set──│                    │
```

**PKCE**: 
- App generates random `code_challenge` and `code_verifier`
- Authlib handles this automatically with `code_challenge_method: S256`
- Protects against authorization code interception attacks

### Session Management

- Flask uses secure, HTTP-only cookies for session storage
- User info and tokens stored in `session["user"]`
- Session expiry: browser session (or 31 days default)
- Logout clears Flask session and redirects to Keycloak logout

### Load Balancing

The nginx load balancer uses **IP hash** (sticky sessions):
- Same client always routes to same Keycloak instance
- Preserves session affinity during OIDC flow
- If one instance fails, session is lost (see Keycloak HA for session replication)

## Dependencies

See `requirements.txt`:
- **flask**: Web framework
- **authlib**: OAuth2/OIDC library
- **requests**: HTTP library
- **python-dotenv**: Environment variable management (optional, for .env files)

## Troubleshooting

### "Invalid Client" Error

**Symptom**: Keycloak returns `invalid_client` when exchanging code for token

**Cause**: Client secret mismatch or client not configured in Keycloak

**Fix**:
1. Verify `OAUTH2_CLIENT_SECRET` matches Keycloak client configuration
2. Check client is in realm `myorg` with ID `test_web_app`
3. Verify client redirect URI includes `http://localhost:5000/callback`

```bash
# Verify OIDC client configuration
curl -s http://localhost:8080/realms/myorg/.well-known/openid-configuration | jq .
```

### "Redirect URI Mismatch"

**Symptom**: Keycloak rejects redirect to `http://localhost:5000/callback`

**Fix**:
1. Open Keycloak Admin Console: http://localhost:8080/admin
2. Go to realm `myorg` → **Clients** → `test_web_app`
3. Check **Valid Redirect URIs** contains: `http://localhost:5000/callback`
4. Check **Web Origins** (for CORS)

### Session Not Persisting After Reload

**Cause**: Flask session cookie not being sent or Flask session secret mismatch

**Fix**:
1. Check browser console for cookies (should see `session=...`)
2. Verify `FLASK_SECRET` is consistent across app restarts
3. Check logs: `docker compose logs flask-app`

### Keycloak Login Page Not Loading

**Symptom**: Browser redirects to Keycloak but shows 404 or error

**Cause**: `OAUTH2_ISSUER_PUBLIC` is incorrect or Keycloak is not accessible

**Fix**:
1. Verify Keycloak is running: `docker compose ps`
2. Test manually: `curl http://localhost:8080/health`
3. Check `OAUTH2_ISSUER_PUBLIC` environment variable
4. For Docker: ensure app and Keycloak are on same network (`keycloak-net`)

## Files

| File | Purpose |
|------|---------|
| `app.py` | Main Flask application (routes, OIDC client setup) |
| `requirements.txt` | Python dependencies |
| `Dockerfile` | Container image definition |
| `.env.example` | Environment variable template |
| `templates/base.html` | Base HTML template (navbar, etc.) |
| `templates/index.html` | Home page (login button, session display) |
| `README.md` | This file |

## Development

### Running Tests Locally

```bash
# Install test dependencies
pip install pytest pytest-mock

# Run tests (if implemented)
pytest
```

### Debugging

Enable Flask debug mode:

```bash
export FLASK_DEBUG=1
python app.py
```

View app logs in Docker:

```bash
docker compose logs -f flask-app
```

## Production Considerations

⚠️ **This is a demo app. For production:**

- [ ] Use environment variables or secrets management for all credentials
- [ ] Enable HTTPS (TLS termination at nginx)
- [ ] Use production-grade session storage (Redis, etc.)
- [ ] Implement CSRF protection
- [ ] Add rate limiting to prevent brute force
- [ ] Use strong, randomly-generated `FLASK_SECRET` (not default)
- [ ] Implement proper logging and monitoring
- [ ] Audit token scopes (currently requests: openid, profile, email)

## References

- [Authlib Documentation](https://docs.authlib.org/en/latest/)
- [OAuth2 Authorization Code Flow](https://tools.ietf.org/html/rfc6749#section-1.3.1)
- [PKCE (RFC 7636)](https://tools.ietf.org/html/rfc7636)
- [Keycloak OIDC Protocol](https://www.keycloak.org/docs/latest/server_admin/#_oidc)
- [OpenID Connect 1.0](https://openid.net/specs/openid-connect-core-1_0.html)

## Support

For issues related to:
- **Keycloak HA setup**: See `/home/serafin/work/apps4tests/keycloak/README.mdr`
- **SAML app**: See `/home/serafin/work/apps4tests/keycloak/flask-saml-app/README.mdr`
- **Terraform IaC**: See `/home/serafin/work/apps4tests/keycloak/terraform/README.md`
