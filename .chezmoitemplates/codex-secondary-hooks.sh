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
const lifecycle = [
  ["SessionStart", "codex-sessionstart-hook.js", 30],
  ["UserPromptSubmit", "codex-hook.js", 30],
  ["Stop", "codex-stop-hook.js", 60],
];

let changed = false;
for (const [event, script, timeout] of lifecycle) {
  const groups = hooks[event] ??= [];
  const path = ".hindsight/coding-agents/dist/" + script;
  if (groups.some(group => group.hooks.some(hook => hook.command?.includes(path)))) continue;
  groups.push({
    hooks: [{ type: "command", command: "node \"$HOME/" + path + "\"", timeout }],
  });
  changed = true;
}

process.stdout.write(changed ? JSON.stringify(config, null, 2) + "\n" : original);
'
