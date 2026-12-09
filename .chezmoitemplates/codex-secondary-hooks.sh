#!/bin/sh
# Merge only Hindsight's lifecycle hooks into the secondary environment.
set -eu

dist="$HOME/.hindsight/coding-agents/dist"
for script in codex-sessionstart-hook.js codex-hook.js codex-stop-hook.js; do
  if [ ! -f "$dist/$script" ]; then
    cat
    exit
  fi
done

exec "${node_command[@]}" -e '
const { readFileSync } = require("node:fs");
const original = readFileSync(0, "utf8");
const config = original.trim() ? JSON.parse(original) : {};
const hooks = config.hooks ??= {};
{{ includeTemplate "codex-hindsight-hooks.js" . }}

const changed = updateHindsightHooks(hooks, true);
process.stdout.write(changed ? JSON.stringify(config, null, 2) + "\n" : original);
'
