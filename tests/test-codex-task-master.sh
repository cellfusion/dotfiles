#!/usr/bin/env bash
set -u
. "$(dirname "$0")/lib/assert.sh"

node --test "$CHEZMOI_SOURCE/tests/test-codex-task-master.mjs"
assert_eq "$?" 0 'Task Master MCP scopes repositories and serializes updates'
assert_summary
