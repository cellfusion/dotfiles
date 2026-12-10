#!/usr/bin/env bash
# 共通の判断原則と作業別スキルの配布、退役した指示の除外を検証する。
set -u
. "$(dirname "$0")/lib/assert.sh"

matches="$(rg -ni 'sdd|subagent-driven-development' \
  "$CHEZMOI_SOURCE/.chezmoitemplates/agent-skills" || true)"
assert_eq "$matches" "" \
  'agent-skills: SDD と subagent-driven-development の参照を残さない'

# 各 CLI が読むファイルに共通原則を一度だけ展開する。
principles="$(render_template 'agent-instructions/common.md' codex)"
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
  assert_contains "$rendered" "$principles" "$target: 共通原則の本文を含む"
  assert_eq "$(printf '%s\n' "$rendered" | grep -c '^# Engineering Agent Principles$')" \
    "1" "$target: 共通原則を一度だけ含む"
  assert_contains "$rendered" 'Pi is the default runtime for new top-level coding agent' \
    "$target: 新規のトップレベル起動は Pi を既定にする"
  assert_not_contains "$rendered" 'Codex is my primary coding agent' "$target: 旧ランタイム方針を含まない"
  assert_not_contains "$rendered" 'over9k:todo' "$target: Herdr の TODO ブロックを含まない"
  for detail in '## Before Changes' '## Explore the Solution Space' '## Explain Problems and Blockers' '## Worktree-based Git workflow'; do
    assert_not_contains "$rendered" "$detail" "$target: 詳細手順 $detail を常時ロードしない"
  done
  for skill in technical-decision-making worktree-workflow engineering-communication agent-communication pi-runtime natural-japanese technical-writing-review; do
    assert_contains "$rendered" "\`$skill\`" "$target: $skill に誘導する"
  done
  for retired in task-routing brainstorming writing-plans executing-plans multi-agent-development; do
    assert_not_contains "$rendered" "$retired" "$target: 退役した $retired に誘導しない"
  done
done

for skill in technical-decision-making worktree-workflow engineering-communication; do
  shared="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.agents/skills/$skill/SKILL.md")"
  assert_eq "$?" "0" "$skill: 共有スキルを展開できる"
  claude="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.config/claude/skills/$skill/SKILL.md")"
  assert_eq "$?" "0" "$skill: Claude 用スキルを展開できる"
  assert_eq "$claude" "$shared" "$skill: 配布先の本文は一致する"
  assert_contains "$shared" "name: $skill" "$skill: frontmatter の name がディレクトリ名と一致する"
  assert_contains "$shared" 'description:' "$skill: 発動条件を持つ"
  case "$skill" in
    technical-decision-making) section='## Evaluate Trade-offs' ;;
    worktree-workflow) section='git merge --no-ff <task-branch>' ;;
    engineering-communication) section='## Explain Problems and Blockers' ;;
  esac
  assert_contains "$shared" "$section" "$skill: 詳細手順をスキルに置く"
done

for skill in agent-communication pi-runtime natural-japanese technical-writing-review; do
  shared="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.agents/skills/$skill/SKILL.md")"
  assert_eq "$?" "0" "$skill: 既存の共有スキルを展開できる"
  assert_contains "$shared" "name: $skill" "$skill: 既存のルーティング名を保持する"
done

# Pi も読む共有スキルに、他ランタイム専用の委任・昇格手順を埋め込まない。
for skill in \
  architecture-decision-records create-pr design-checkpoint-review experiment-to-article \
  finishing-a-development-branch pr-review pr-review-lite receiving-code-review \
  requesting-code-review systematic-debugging technical-writing-review \
  test-driven-development using-git-worktrees verification-before-completion
do
  shared="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/.agents/skills/$skill/SKILL.md")"
  assert_eq "$?" "0" "$skill: Pi が読む共有スキルを展開できる"
  assert_contains "$shared" 'native delegation mechanism available and authorized in the current runtime' \
    "$skill: 稼働中ランタイムで許可された委任手段を選ぶ"
  assert_not_contains "$shared" 'sandbox_permissions=require_escalated' \
    "$skill: Codex 固有の昇格引数を共有スキルに持ち込まない"
done

for ref in SKILL.md references/herdr-core.md; do
  target=".agents/skills/agent-communication/$ref"
  rendered="$(chezmoi cat --source "$CHEZMOI_SOURCE" "$HOME/$target")"
  assert_eq "$?" "0" "$target: Pi 向けに展開できる"
  assert_not_contains "$rendered" 'read `herdr-core`' "$target: 配布を終了したスキルを要求しない"
  assert_not_contains "$rendered" 'Read `herdr-core`' "$target: 配布を終了したスキルを要求しない"
done
assert_contains "$rendered" 'hc --skill' 'Herdr Core: インストール済み CLI の手順を使う'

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
