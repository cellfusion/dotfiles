#!/usr/bin/env bash
# 配布済み JSON Schema と implementer prompt の契約を検証する。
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

assert_eq() {
  TESTS_RUN=$((TESTS_RUN + 1))
  if [ "$1" = "$2" ]; then
    pass "$3"
  else
    fail "$3 (expected: $2 / actual: $1)"
  fi
}

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
json_schema="$root/private_dot_agents/skills/_shared/scripts/executable_json-schema"

implementer_schema="$(chezmoi execute-template --source "$root" \
  '{{ includeTemplate "agent-defs/schemas/implementer.json" . }}' 2>/dev/null || true)"
implementer_schema_file="$tmp/implementer.json"
printf '%s' "$implementer_schema" > "$implementer_schema_file"

implementer_required="$(node -e '
const schema = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
process.stdout.write(schema.required.slice().sort().join(","));
' "$implementer_schema_file" 2>/dev/null || true)"
assert_eq "$implementer_required" \
  'baseHead,changedFiles,decisionRequestPath,reportPath,round,status,summary' \
  'implementer schema の required が完全集合である'

implementer_closed="$(node -e '
const schema = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
process.stdout.write(String(schema.additionalProperties === false));
' "$implementer_schema_file" 2>/dev/null || true)"
assert_eq "$implementer_closed" true 'implementer schema の additionalProperties が false である'

implementer_status_enum="$(node -e '
const schema = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
process.stdout.write(schema.properties.status.enum.slice().sort().join(","));
' "$implementer_schema_file" 2>/dev/null || true)"
assert_eq "$implementer_status_enum" 'BLOCKED,DONE,DONE_WITH_CONCERNS,NEEDS_CONTEXT' \
  'implementer status enum が 4 値である'

implementer_property_types="$(node -e '
const schema = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const properties = schema.properties;
process.stdout.write(JSON.stringify([
  properties.status.type,
  properties.round.type,
  properties.reportPath.type,
  properties.decisionRequestPath.type
]));
' "$implementer_schema_file" 2>/dev/null || true)"
assert_eq "$implementer_property_types" \
  '["string","integer",["string","null"],["string","null"]]' \
  'implementer status/round/reportPath/decisionRequestPath の type が正しい'

implementer_round_minimum="$(node -e '
const schema = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
process.stdout.write(String(schema.properties.round.minimum));
' "$implementer_schema_file" 2>/dev/null || true)"
assert_eq "$implementer_round_minimum" 0 'implementer round の minimum が 0 である'

implementer_valid_status=0
node - "$implementer_schema_file" "$json_schema" <<'NODE' || implementer_valid_status=$?
const fs = require('fs')
const schema = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))
const { validateSchema } = require(process.argv[3])
const instance = {
  baseHead: '281bf9a6bea53b8e802a2fcb62daef2b1a652f4e',
  changedFiles: ['.chezmoitemplates/agent-defs/prompts/implementer.md'],
  summary: 'Implemented the contract.',
  decisionRequestPath: null,
  status: 'DONE',
  round: 0,
  reportPath: '/private/tmp/report/log.md'
}
const errors = validateSchema(schema, instance, '')
if (errors.length) {
  console.error(errors.join('\n'))
  process.exit(1)
}
NODE
assert_eq "$implementer_valid_status" 0 'implementer の全 required 欄を持つ valid instance が通る'

implementer_invalid_status=0
node - "$implementer_schema_file" "$json_schema" <<'NODE' || implementer_invalid_status=$?
const fs = require('fs')
const schema = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))
const { validateSchema } = require(process.argv[3])
const instance = {
  baseHead: 'base',
  changedFiles: [],
  summary: 'summary',
  decisionRequestPath: null,
  status: 'UNKNOWN',
  round: -1,
  reportPath: 'relative/log.md'
}
if (validateSchema(schema, instance, '').length === 0) process.exit(1)
NODE
assert_eq "$implementer_invalid_status" 0 '未知 status と負の round を拒否する'


printf 'SUMMARY %d %d\n' "$TESTS_RUN" "$TESTS_FAILED"
test "$TESTS_FAILED" -eq 0
