#!/usr/bin/env bash
# agent-skills の退役名と、各エージェントへの共通 worktree ルールの配布を検証する。
set -u
. "$(dirname "$0")/lib/assert.sh"

matches="$(rg -ni 'sdd|subagent-driven-development' \
  "$CHEZMOI_SOURCE/.chezmoitemplates/agent-skills" || true)"
assert_eq "$matches" "" \
  'agent-skills: SDD と subagent-driven-development の参照を残さない'

# 各 CLI が読むファイルに本文を展開し、import 対応の違いに依存しない。
workflow="$(render_template 'agent-instructions/worktree-workflow.md' codex)"
for target in \
  .pi/agent/AGENTS.md \
  .config/claude/CLAUDE.md \
  .config/codex/AGENTS.md \
  .agents/AGENTS.md \
  .config/opencode/AGENTS.md \
  .codex/AGENTS.md
do
  rendered="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/$target")"
  assert_eq "$?" "0" "$target: chezmoi で展開できる"
  assert_contains "$rendered" "$workflow" "$target: 共通 worktree 本文を含む"
  for rule in \
    'Codex is my primary coding agent' \
    'pstack:poteto-mode' \
    'pstack:technical-writing' \
    '## Documentation Format Preferences' \
    'Prefer text-based diagram formats such as Mermaid' \
    'Prefer Markdown tables' \
    'Do not make excuses or justify your own mistakes.' \
    '## Explaining Work to the User' \
    '## Deliver the requested implementation' \
    'Format the owned changes before committing'
  do
    assert_contains "$rendered" "$rule" "$target: 共通指示 $rule を含む"
  done
  for retired in task-routing brainstorming writing-plans executing-plans multi-agent-development; do
    assert_not_contains "$rendered" "$retired" "$target: 退役した $retired に誘導しない"
  done
  assert_eq "$(printf '%s\n' "$rendered" | grep -c '^## Documentation Format Preferences$')" \
    "1" "$target: 文書形式の共通指示を重複させない"
  assert_eq "$(printf '%s\n' "$rendered" | grep -c '^## Worktree-based Git workflow$')" \
    "1" "$target: ルールを重複させない"
done

assert_contains "$workflow" 'git merge --no-ff' 'worktree: merge commit 方針を保持する'
assert_contains "$workflow" 'coherent changes on that branch' 'worktree: 作業ブランチで意味のある単位を commit する'
assert_contains "$workflow" 'do not substitute copying their files directly' 'worktree: snapshot のコピーで merge を置き換えない'

pi="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.pi/agent/AGENTS.md")"
for heading in \
  '## Project to-do lists (Herdr)' \
  '## Explaining Work to the User' \
  '## Deliver the requested implementation'
do
  assert_contains "$pi" "$heading" "Pi: 既存メモリ $heading を保持する"
done
codex_execution="$(render_template 'agent-instructions/codex-execution.md' codex)"
assert_eq "$?" "0" 'Codex: 共通の実行指示を展開できる'
for target in .config/codex/AGENTS.md .codex/AGENTS.md; do
  rendered="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/$target")"
  assert_eq "$(printf '%s\n' "$rendered" | grep -c '^## Task execution$')" \
    "1" "$target: 実行指示の見出しを一度だけ含む"
  assert_contains "$rendered" "$codex_execution" "$target: 共通の実行指示を含む"
  assert_contains "$rendered" '`update_plan`' "$target: Codex の進捗管理ツールを指定する"
  assert_contains "$rendered" 'Use Task Master for Issue development' "$target: Issue 開発では Task Master を使う"
  assert_not_contains "$rendered" '## Project to-do lists (Herdr)' "$target: Herdr の TODO 記録指示を含まない"
done

# Issue development makes Task Master available under Auto; design adds PRD operations.
for profile in request-router design; do
  rendered="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.config/codex/$profile.config.toml")"
  assert_eq "$?" "0" "Codex $profile: プロフィールを展開する"
  assert_contains "$rendered" 'default_permissions = "development"' "Codex $profile: 開発サンドボックスを選ぶ"
  assert_contains "$rendered" '[mcp_servers.task_master]' "Codex $profile: Task Masterを設定する"
  if [ "$profile" = request-router ]; then
    assert_contains "$rendered" 'approvals_reviewer = "auto_review"' 'Codex router: Auto-review を選ぶ'
    assert_contains "$rendered" 'args = ["development"]' 'Codex router: 通常開発の操作を選ぶ'
    assert_not_contains "$rendered" '[mcp_servers.task_master.tools.parse_prd]' 'Codex router: PRD解析を公開しない'
    assert_not_contains "$rendered" 'apps = false' 'Codex router: Apps の利用可否を基底設定から引き継ぐ'
    assert_not_contains "$rendered" '[mcp_servers."hindsight"]' 'Codex router: Hindsight の接続先を基底設定から引き継ぐ'
    assert_not_contains "$rendered" 'create-pr/SKILL.md' 'Codex router: PR 作成スキルを無効化しない'
  else
    assert_contains "$rendered" 'approvals_reviewer = "user"' 'Codex design: モデルを使う操作は人間の確認へ回す'
    assert_contains "$rendered" 'args = ["design"]' 'Codex design: 設計の操作を選ぶ'
    assert_contains "$rendered" '[mcp_servers.task_master.tools.parse_prd]' 'Codex design: PRD解析に追加のレビューを設定する'
  fi
done

router_trust_fixture() (
  set -e
  local destination
  destination="$(mktemp -d)"
  trap 'rm -rf -- "$destination"' EXIT
  mkdir -p "$destination/.config/codex"
  local target="$destination/.config/codex/request-router.config.toml"
  cat > "$target" <<'TOML'
[hooks.state."/test/codex/hooks.json:user_prompt_submit:0:0"]
enabled = true
trusted_hash = "sha256:hindsight"

[hooks.state."pstack@pstack-claude:hooks/codex-hooks.json:session_start:0:0"]
enabled = true
trusted_hash = "sha256:pstack"
TOML
  local rendered
  rendered="$(chezmoi cat --source "$CHEZMOI_SOURCE" --destination "$destination" "$target")"
  printf '%s\n' "$rendered" | python3 -c '
import sys, tomllib

state = tomllib.load(sys.stdin.buffer)["hooks"]["state"]
assert state["/test/codex/hooks.json:user_prompt_submit:0:0"] == {
    "enabled": True, "trusted_hash": "sha256:hindsight",
}
assert state["pstack@pstack-claude:hooks/codex-hooks.json:session_start:0:0"] == {
    "enabled": False, "trusted_hash": "sha256:pstack",
}
'
)
router_trust_fixture
assert_eq "$?" '0' 'Codex router: hook の承認情報を保持し pstack の SessionStart を無効にする'

claude_link="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.claude/CLAUDE.md")"
assert_eq "$claude_link" "$HOME/.config/claude/CLAUDE.md" '直接起動 Claude: 管理中の共通指示へリンクする'

# pstack is available in the router but stays off in the secretary profiles.
router="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.config/codex/request-router.config.toml")"
secretary="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.config/codex/executive-secretary.config.toml")"
for profile in router secretary; do
  case "$profile" in
    router) rendered="$router"; pstack_enabled=True ;;
    secretary) rendered="$secretary"; pstack_enabled=False ;;
  esac
  printf '%s\n' "$rendered" | python3 -c '
import sys, tomllib

cfg = tomllib.load(sys.stdin.buffer)
pstack = "pstack@pstack-claude"
enabled = sys.argv[1] == "True"
assert cfg["features"]["plugins"] is enabled
assert cfg["plugins"][pstack]["enabled"] is enabled
assert not any(value["enabled"] for key, value in cfg["plugins"].items() if key != pstack)
if enabled:
    assert cfg["hooks"]["state"][f"{pstack}:hooks/codex-hooks.json:session_start:0:0"]["enabled"] is False
    assert "pstack:poteto-mode" in cfg["developer_instructions"]
' "$pstack_enabled"
  assert_eq "$?" '0' "$profile: loads the intended plugins and keeps pstack routing on demand"
done

for target in .codex/AGENTS.md .config/opencode/AGENTS.md; do
  assert_eq "$(grep -Fxc "$target" "$CHEZMOI_SOURCE/.chezmoiremove" || true)" \
    "0" "$target: 旧削除指定と競合しない"
done

# 会話内の調査が Vault 書き込みに切り替わらないよう、発動条件と本文の両方を確認する。
for base in .agents/skills .config/claude/skills; do
  prose="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/$base/technical-writing-review/SKILL.md")"
  assert_contains "$prose" 'only when the user explicitly requests independent technical prose review' \
    "$base: 独立レビューは明示依頼時だけ起動する"
  research="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/$base/research/SKILL.md")"
  assert_eq "$?" "0" "$base: research を展開できる"
  assert_contains "$research" '会話内で完結する調査や、実装・デバッグに必要な下調べには使わない' \
    "$base: 会話内の調査を自動発動条件から除外する"
  assert_contains "$research" 'スキル本文が読み込まれただけでは、Vault を作成・更新する理由にならない' \
    "$base: 本文の読み込みと保存指示を区別する"
done

# 履歴は合成データのみ。パスや生の記録を集計結果に含めない。
audit="$CHEZMOI_SOURCE/private_dot_local/bin/executable_agent-skill-audit"
fixture="$(mktemp -d)" || exit 1
trap 'rm -rf -- "$fixture"' EXIT
printf '%s\n' \
  '{"timestamp":"2026-11-11T23:30:00-01:00","skill":"task-routing","runId":"PRIVATE-ID","event":"started","prompt":"PRIVATE-TEXT"}' \
  '{"at":"2026-11-12T12:00:00Z","skillName":"task-routing","runId":"PRIVATE-ID","event":"completed","artifactPaths":["/PRIVATE-PATH"]}' \
  '{"at":"2026-11-12","skill":"task-routing","runId":"PRIVATE-ID","event":"finished"}' \
  '{"at":"2026-11-12","skill":"task-routing","runId":"start-only","event":"started"}' \
  '{"at":"2026-11-12","skill":"test-driven-development","runId":"PRIVATE-ID","event":"blocked"}' \
  '{"at":"2026-11-12","skill":"test-driven-development","event":"started"}' \
  '{"at":"2026-11-13T00:00:00Z","skill":"outside-window","runId":"next","event":"started"}' \
  'not-json' > "$fixture/audit.jsonl"
result="$(SKILL_AUDIT_ROOT="$fixture" python3 "$audit" --since 2026-11-12 --until 2026-11-13)"
assert_eq "$?" '0' 'skill audit: 既定の監査ルートを読める'
assert_not_contains "$result" 'PRIVATE-' 'skill audit: ID・本文・パスを出力しない'
assert_not_contains "$result" 'outside-window' 'skill audit: 終了日を含めない'
printf '%s\n' "$result" | python3 -c '
import json, sys
r = json.load(sys.stdin)
s = r["skills"]
assert s["task-routing"]["started"] == 2
assert s["task-routing"]["paired_runs"] == 1
assert s["task-routing"]["start_only_runs"] == 1
assert s["test-driven-development"]["end_only_runs"] == 1
assert r["ignored"] == {"invalid_json_or_date": 1, "uncorrelated_lifecycle_event": 1}
'
assert_eq "$?" '0' 'skill audit: UTC 日付、旧形式、未対応の開始・終端を区別する'
python3 "$audit" --log "$fixture/missing.jsonl" >/dev/null 2>&1
assert_eq "$?" '1' 'skill audit: ログ未取得を空の集計と区別する'
python3 "$audit" --since 2026-11-13 --until 2026-11-12 >/dev/null 2>&1
assert_eq "$?" '2' 'skill audit: 逆転した日付範囲を拒否する'

assert_summary
