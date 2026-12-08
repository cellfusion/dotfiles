#!/usr/bin/env bash
set -o pipefail
(
# Register Hindsight while preserving each environment's own Codex settings.
set -eu

server="$HOME/.hindsight/coding-agents/dist/mcp-server.js"
if [ ! -f "$server" ]; then
  cat
  exit
fi

exec "${node_command[@]}" -e '
const { readFileSync } = require("node:fs");
const current = readFileSync(0, "utf8");
const hindsightTable = /^\s*\[\s*mcp_servers\s*\.\s*(?:hindsight|"hindsight"|\x27hindsight\x27)\s*[\].]/m;
if (hindsightTable.test(current)) {
  process.stdout.write(current);
} else {
  const separator = !current || current.endsWith("\n\n") ? "" : current.endsWith("\n") ? "\n" : "\n\n";
  process.stdout.write(current + separator + [
    "[mcp_servers.hindsight]",
    "command = \"node\"",
    "args = [" + JSON.stringify(process.argv[1]) + "]",
    "env = { HINDSIGHT_MCP_HARNESS = \"codex\" }",
    "",
  ].join("\n"));
}
' "$server"
) | (
{{ includeTemplate "codex-permissions.sh" . }}
)
