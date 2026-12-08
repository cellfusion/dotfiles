#!/usr/bin/env bash
# ~/.config/codex/config.toml の model、
# モデルの未設定時の既定値を補い、権限は codex-permissions.sh で管理する。
# model_context_window と model_auto_compact_token_limit は固定しない。
# Codex のモデルカタログにあるモデル別デフォルトを使い、モデル切替にも追従させる。
#
# 全体を管理しない理由: [projects] の trust_level は Codex が対話中に
# 「このディレクトリを信頼するか」と聞くたびに自動追記する。全体を管理すると
# 追記のたびに chezmoi diff が汚れ、apply で巻き戻ってしまう。
# MCP は実ファイルを正とし、不要サーバーの除外と Hindsight の初期登録を行う。
#
# chezmoi の modify_ スクリプトは現在のファイルを stdin で受け取り、
# 変更後の内容を stdout に出す。ファイルが無い場合は stdin が空になる。
set -eu

MODEL='gpt-5.6-terra'
EFFORT='medium'
HINDSIGHT_SERVER="$HOME/.hindsight/coding-agents/dist/mcp-server.js"
HINDSIGHT_INSTALLED=0
if [ -f "$HINDSIGHT_SERVER" ]; then
  HINDSIGHT_INSTALLED=1
fi

# 最初のセクションヘッダ（[ で始まる行）より前だけを書き換える。
# [mcp_servers.foo] の中に model キーがあっても触らない。
# model と model_reasoning_effort は前方一致が重なるが、`^model[ \t]*=` は
# `model_reasoning_effort =` にマッチしない（model の直後が _ のため）。
awk \
  -v model="$MODEL" \
  -v effort="$EFFORT" \
  -v hindsight_installed="$HINDSIGHT_INSTALLED" \
  -v hindsight_server="$HINDSIGHT_SERVER" '
BEGIN {
  in_section = 0
  skip_mcp = 0
  seen_model = 0
  seen_effort = 0
  seen_hindsight = 0
}

# 除外対象の mcp_servers テーブル（本体とその子テーブル）かどうか。
# `(\.|\])` で終端することで、serena を消しても serena-extra は前方一致で
# 誤爆させない。
function removed_mcp(header) {
  return header ~ /^\[mcp_servers\.(context7|fetch|playwright|serena|unityMCP)(\.|\])/
}

function add_top_level(added) {
  added = 0
  if (!seen_model)              { print "model = \"" model "\"";                         seen_model = 1;              added = 1 }
  if (!seen_effort)             { print "model_reasoning_effort = \"" effort "\"";       seen_effort = 1;             added = 1 }
  return added
}

# 最初のセクションに入る直前で、まだ書いていないキーを補う。
/^\[/ {
  if ($0 ~ /^\[mcp_servers\.hindsight(\.|\])/) seen_hindsight = 1
  if (!in_section) {
    if (add_top_level()) print ""
    in_section = 1
  }
  skip_mcp = removed_mcp($0)
  if (skip_mcp) next
  print
  next
}

# 除外対象セクションの中身（子テーブル含む）を、次の対象外セクションまで捨てる。
skip_mcp { next }

!in_section && /^model[ \t]*=/ {
  seen_model = 1
}

!in_section && /^model_reasoning_effort[ \t]*=/ {
  seen_effort = 1
}

!in_section && /^(model_context_window|model_auto_compact_token_limit)[ \t]*=/ {
  # Remove legacy global overrides so Codex can use defaults from the selected model catalog.
  next
}

{ print }

# セクションが無い入力にも既定値を補う。
END {
  if (!in_section) add_top_level()
  if (hindsight_installed && !seen_hindsight) {
    print ""
    print "[mcp_servers.hindsight]"
    print "command = \"node\""
    print "args = [\"" hindsight_server "\"]"
    print "env = { HINDSIGHT_MCP_HARNESS = \"codex\" }"
  }
}
'
