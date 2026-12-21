#!/bin/bash
#
# install-hooks.sh: install the secret scan as this clone's pre-commit hook.
#
# Git hooks are not versioned, so run this once after every fresh clone:
#
#   scripts/install-hooks.sh

set -eu

repo_root="$(git rev-parse --show-toplevel)"
hook_path="$(git rev-parse --git-path hooks/pre-commit)"

mkdir -p "$(dirname "$hook_path")"
cat >"$hook_path" <<'HOOK'
#!/bin/sh
# Installed by scripts/install-hooks.sh. Blocks commits that contain secrets.
exec "$(git rev-parse --show-toplevel)/scripts/secret-scan.sh"
HOOK
chmod +x "$hook_path" "$repo_root/scripts/secret-scan.sh"

echo "Installed pre-commit hook at $hook_path"
