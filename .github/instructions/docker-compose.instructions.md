---
applyTo: "**/compose.yaml"
---

# Docker Compose Standards

## Compose configuration conventions

Follow the conventions already used by the existing stacks in this repository.

- Use the filename `compose.yaml` for all stack definitions; do not create `docker-compose.yml` variants.
- Keep a single root `services:` mapping, with each app defined as its own service block.
- Prefer `image:` for standard upstream containers and `build:` only for repo-local custom images such as `ldap/`.
- Set `restart: unless-stopped` on services unless a specific app requires a different lifecycle.
- Include `TZ: "Europe/Warsaw"` in environment blocks whenever the container supports it.
- Use explicit host-to-container port mappings in the form `"HOST:CONTAINER"`, ensure unique host ports across the stack.
- Keep persistence in named volumes rather than bind-mounting host directories unless the app intentionally expects local files or config. Volume names should be descriptive and service-related, for example `jenkinsdir`, `mariadb-data`, `cellsdir`, `nocodb_data`.
- Ensure explicit `networks:` definition; prefer explicit `bridge` networks for internal app stacks and `external: true` network naming for cross-stack share.
- For networks definition prefer 24-bit masks (e.g., `255.255.255.0`) for internal bridge networks.
- Express dependencies with `depends_on:` and, where available, container health gating such as `condition: service_healthy`.
- Add `healthcheck:` sections when a service has a clear readiness endpoint or shell-based probe; prefer minimal probes over complex startup loops.
- Ensure YAML syntax adhere to linting rules defined in `.yamllint`. Use 2-space indentation consistently and quote environment values that are strings.
- Keep service names predictable and descriptive (`mariadb`, `nginx`, `keycloak-1`, `flask-app`, `cronmaster`, `openldap`, `lam`, `app`) instead of generic placeholders.

When creating or updating a Docker Compose file, match the repo’s patterns first and only introduce a new convention when it is clearly needed for the app’s architecture or runtime behavior.

## Docker Compose operations

- prepare shell scripts for starting, restarting, stopping and destroying Docker Compose stacks.
- ensure scripts handle environment variables and network dependencies correctly.
- include health checks and readiness probes in the scripts to verify service availability after operations.
- log the status of each service after performing operations to aid in debugging and monitoring.
- ensure Podman compatibility by using the `podman-compose` tool and verifying that all Docker Compose commands work as expected with Podman.
- document any deviations or special handling required for Podman in the stack-specific scripts or README files.
