#!/usr/bin/env bash
# 現行の配布対象と廃止済みファイルの回収を検証する。
set -u

TESTS_RUN=0
TESTS_FAILED=0

pass() {
  printf '  ok: %s\n' "$1"
}

fail() {
  TESTS_FAILED=$((TESTS_FAILED + 1))
  printf '  FAIL: %s\n' "$1" >&2
}

assert_contains() {
  TESTS_RUN=$((TESTS_RUN + 1))
  case "$1" in
    *"$2"*) pass "$3" ;;
    *) fail "$3 (missing: $2)" ;;
  esac
}

root="$(cd "$(dirname "$0")/.." && pwd)"
managed="$(chezmoi managed --source "$root" --include=files)" || exit 1
removed="$(chezmoi execute-template --source "$root" < "$root/.chezmoiremove")" || exit 1

assert_retired() {
  local target="$1"
  TESTS_RUN=$((TESTS_RUN + 1))
  if grep -Fxq "$target" <<< "$managed"; then
    fail "$target still distributed"
  else
    pass "$target retired"
  fi
  TESTS_RUN=$((TESTS_RUN + 1))
  if grep -Fxq "$target" <<< "$removed"; then
    pass "remove installed $target"
  else
    fail "missing removal for $target"
  fi
}

for prefix in .agents .config/claude; do
  for skill in task-routing brainstorming writing-plans executing-plans multi-agent-development; do
    assert_retired "$prefix/skills/$skill/SKILL.md"
  done
done
for role in implementer final-reviewer synthesizer reviewer researcher review-synthesizer; do
  for target in ".agents/agent-defs/prompts/$role.md" ".agents/agent-defs/schemas/$role.json" \
    ".config/claude/agents/$role.md" ".config/codex/agents/$role.toml"; do
    assert_contains "$managed" "$target" "distribute $target"
  done
done

for role in spec-author plan-author plan-auditor architectural-implementer intake-router escalation-judge task-reviewer re-reviewer; do
  for target in ".agents/agent-defs/prompts/$role.md" ".agents/agent-defs/schemas/$role.json" \
    ".config/claude/agents/$role.md" ".config/codex/agents/$role.toml"; do
    assert_retired "$target"
  done
done

for script in escalation-policy mad-escalation-controller mad-outcome-record mad-route-record mad-route-summary \
  plan-dependency-validate task-brief mad-plan-parser.js; do
  assert_retired ".agents/skills/multi-agent-development/scripts/$script"
done
for script in mad-contract.js mad-outcome.js mad-route.js; do
  assert_retired ".local/share/agent-config/$script"
done
assert_retired '.local/share/hermes-secretary/tasks/progress.py'

for script in mad-worktree review-bundle; do
  assert_contains "$managed" ".agents/skills/multi-agent-development/scripts/$script" "distribute $script"
done

for prefix in .agents .config/claude; do
  for file in SKILL.md references/review-criteria.md references/reviewer-prompts.md; do
    assert_contains "$managed" "$prefix/skills/technical-writing-review/$file" \
      "technical writing review: $prefix/$file を配る"
  done
done

printf 'SUMMARY %d %d\n' "$TESTS_RUN" "$TESTS_FAILED"
test "$TESTS_FAILED" -eq 0
