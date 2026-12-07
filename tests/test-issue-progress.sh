#!/usr/bin/env bash
set -u
source "$(dirname "$0")/lib/assert.sh"

if PYTHONDONTWRITEBYTECODE=1 python3 "$CHEZMOI_SOURCE/tests/test-issue-progress.py"; then
  pass 'Issue progress isolation, questions and handoff'
else
  fail_check 'Issue progress isolation, questions and handoff'
fi
assert_summary
