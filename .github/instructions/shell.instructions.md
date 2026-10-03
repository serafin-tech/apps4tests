---
applyTo: "**/*.sh"
---

# Shell Script Standards

Follow the shell conventions already used in this repository, especially the scripts under `bindplane/`, `tinyproxy/`, `ldap/`, `keycloak/`, and `unbound/`.

## Required style

- Use `#!/bin/bash` as the shebang for Bash scripts unless a script specifically requires a different shell.
- Start scripts with `set -e` for fail-fast behavior; add `set -u` or `set -o pipefail` only when the script’s logic benefits from it and the script is written to handle those failures safely.
- Prefer explicit, readable commands over one-liners; keep the script straight-line and predictable.
- Quote variables consistently, for example `"$VAR"`, `"${ARRAY[@]}"`, and `"$(cmd)"`.
- Use `SCRIPT_DIR` + `BASH_SOURCE[0]` patterns when a script needs to resolve paths relative to its own location.
- Use `mkdir -p`, `mktemp`, and `trap` when creating temporary files or directories to keep scripts idempotent and safe.
- Prefer `if [ -f ... ]` / `if [ -d ... ]` checks and guarded commands over unqualified shell assumptions.
- Use functions for reusable logic and `local` variables inside those functions.
- Keep exit paths and error messages explicit; failed operations should surface a clear message before exiting.
- Preserve the repository’s terminal-friendly style: meaningful progress output, concise status lines, and no noisy debug output in normal execution.

## Repo conventions inferred from existing scripts

- Source files are Bash scripts, not POSIX sh scripts.
- Common repository pattern:

  ```bash
  #!/bin/bash
  set -e

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  cd "$SCRIPT_DIR"
  ```

- Use repo-relative file access after setting `SCRIPT_DIR` instead of hard-coding working directories.
- Use arrays for repeated values when enumerating services, users, or checks, such as the smoke tests in the Keycloak scripts.
- Use `curl -sf`, `grep -q`, and explicit status checks rather than silent `|| true` unless a script intentionally tolerates a non-fatal absence.
- Keep any root/system operations idempotent and safe to re-run.

## ShellCheck requirement (mandatory)

All new and modified shell scripts must be linted with ShellCheck before they are considered complete.

- Run: `shellcheck path/to/script.sh`
- Fix all warnings and errors reported by ShellCheck unless the warning is explicitly documented as acceptable for a justified case.
- For scripts that are expected to be run in CI or as part of smoke testing, include the ShellCheck command in the validation step.
- A script is not ready to merge until it passes `shellcheck` cleanly.

## Validation checklist

Before finishing a shell change, verify:

1. `bash -n script.sh` passes.
2. `shellcheck script.sh` passes with no blocking issues.
3. The script still behaves correctly in the intended environment.
4. The script follows the repo conventions above and uses safe quoting and explicit error handling.

## Do not do

- Do not write scripts that rely on implicit globbing, unquoted variables, or brittle path assumptions.
- Do not use `eval` for user-provided input or command construction.
- Do not add scripts that silently ignore command failures unless the behavior is clearly intentional and well-documented.
- Do not introduce POSIX-only shell style when the repository already uses Bash-specific patterns.
