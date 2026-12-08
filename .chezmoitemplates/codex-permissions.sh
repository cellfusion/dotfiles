#!/usr/bin/env bash
set -eu

# Keep trust, MCP, hooks, and profile definitions outside the managed block.
# Migrate the legacy workspace settings and only manage the keys we use.
awk '
function finish_top_level() {
  print "default_permissions = \"development\""
  print "approval_policy = \"on-request\""
  print "approvals_reviewer = \"auto_review\""
  blank = 1
  top_done = 1
}
function finish_features() {
  print "network_proxy = true"
  blank = 1
  features_done = 1
}
/^# BEGIN chezmoi Codex permissions$/ { managed = 1; next }
/^# END chezmoi Codex permissions$/ { managed = 0; next }
managed { next }
/^[[:space:]]*\[/ {
  if (!top_done) finish_top_level()
  if (features) finish_features()
  features = ($0 ~ /^[[:space:]]*\[features\][[:space:]]*(#.*)?$/)
  legacy = ($0 ~ /^[[:space:]]*\[sandbox_workspace_write\][[:space:]]*(#.*)?$/)
}
legacy { next }
!top_done && /^[[:space:]]*(default_permissions|sandbox_mode|approval_policy|approvals_reviewer)[[:space:]]*=/ { next }
features && /^[[:space:]]*network_proxy[[:space:]]*=/ { next }
/^[[:space:]]*$/ { blank++; next }
{
  if (blank && printed) print ""
  blank = 0
  print
  printed = 1
}
END {
  if (!top_done) finish_top_level()
  if (features) finish_features()
  if (!features_done) {
    print ""
    print "[features]"
    finish_features()
  }
  print ""
}
'

cat <<'PERMISSIONS'
# BEGIN chezmoi Codex permissions
[permissions.research]
description = "Read-only investigation with no shell network access"
extends = ":read-only"

[permissions.research.filesystem]
"~/.ssh" = "deny"
"~/.aws" = "deny"
"~/.config/gcloud" = "deny"
"~/.azure" = "deny"
"~/.kube" = "deny"
"~/.docker/config.json" = "deny"
"~/.config/gh/hosts.yml" = "deny"
"~/.npmrc" = "deny"
"~/.netrc" = "deny"
"~/.git-credentials" = "deny"
"~/.codex/auth.json" = "deny"
"~/.config/codex/auth.json" = "deny"
"~/.codex/config.toml" = "deny"
"~/.config/codex/config.toml" = "deny"
"~/.local/state/codex-permissions-backups" = "deny"
"~/.local/share/task-master" = "deny"

[permissions.research.filesystem."~/.config"]
"codex_*/auth.json" = "deny"
"codex_*/config.toml" = "deny"

[permissions.research.filesystem.":workspace_roots"]
"**/.env" = "deny"
"**/.env.*" = "deny"
"**/.envrc" = "deny"

[permissions.development]
description = "Workspace build, test, and Git with approved development hosts"
extends = "research"

[permissions.development.filesystem]
":tmpdir" = "write"
":slash_tmp" = "write"
"~/.npm/_cacache" = "write"
"~/.bun/install/cache" = "write"
"~/.cargo/registry" = "write"
"~/.cargo/git" = "write"
"~/go/pkg/mod" = "write"
"~/Library/Caches/go-build" = "write"
"~/Library/Caches/pip" = "write"
"~/.cache/uv" = "write"
"~/.local/share/pnpm/store" = "write"
"~/.pub-cache" = "write"

[permissions.development.filesystem.":workspace_roots"]
"." = "write"
".git" = "write"
".git/config" = "read"
".git/hooks" = "read"
".agents" = "read"
".codex" = "read"
".aws" = "deny"

[permissions.development.network]
enabled = true
allow_upstream_proxy = false

[permissions.development.network.domains]
"github.com" = "allow"
"api.github.com" = "allow"
"codeload.github.com" = "allow"
"*.githubusercontent.com" = "allow"
"registry.npmjs.org" = "allow"
"registry.yarnpkg.com" = "allow"
"index.crates.io" = "allow"
"static.crates.io" = "allow"
"crates.io" = "allow"
"pypi.org" = "allow"
"files.pythonhosted.org" = "allow"
"proxy.golang.org" = "allow"
"sum.golang.org" = "allow"
"pub.dev" = "allow"
"storage.googleapis.com" = "allow"

[permissions.integration]
description = "Development plus opt-in local and project-specific test endpoints"
extends = "development"

[permissions.integration.network]
allow_local_binding = true

[permissions.integration.network.domains]
"localhost" = "allow"
"127.0.0.1" = "allow"
"::1" = "allow"

[permissions.maintenance]
description = "Development baseline for explicitly approved tooling maintenance"
extends = "development"
# END chezmoi Codex permissions
PERMISSIONS
