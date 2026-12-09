function updateHindsightHooks(hooks, installed) {
  const lifecycle = [
    ["SessionStart", "codex-sessionstart-hook.js", 30, "Hindsight：起動時の記憶準備"],
    ["UserPromptSubmit", "codex-hook.js", 30, "Hindsight：依頼に関連する記憶を検索"],
    ["Stop", "codex-stop-hook.js", 60, "Hindsight：会話を記憶に保存"],
  ];

  let changed = false;
  for (const [event, script, timeout, statusMessage] of lifecycle) {
    const groups = hooks[event] ?? [];
    const path = ".hindsight/coding-agents/dist/" + script;
    const existing = groups.flatMap(group => group.hooks)
      .filter(hook => hook.command?.includes(path));
    for (const hook of existing) {
      if (hook.statusMessage?.trim()) continue;
      hook.statusMessage = statusMessage;
      changed = true;
    }
    if (existing.length || !installed) continue;

    groups.push({
      hooks: [{ type: "command", command: "node \"$HOME/" + path + "\"", timeout, statusMessage }],
    });
    hooks[event] = groups;
    changed = true;
  }
  return changed;
}
