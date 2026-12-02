#!/bin/bash
# SessionStart hook (matcher: "startup|clear|compact")
# 開発ワークフロースキルのルーターを注入する。
# compact 復帰時は CLAUDE.md の最重要ルール要約も追加する。

set -uo pipefail

INPUT=$(cat)
SOURCE=$(printf '%s' "$INPUT" | jq -r '.source // empty')

ROUTER=$(cat <<'ROUTER_EOF'
<開発ワークフロー>
依頼を読んで、必要なスキルだけを起動する。スキルの起動を応答、調査、確認質問の前提にしない。起動したスキルが明示的な宣言を求める場合だけ宣言する。

開発の計画・実装・レビューは CLAUDE.md の pstack 方針に従う。明確な小変更は直接実装して確認する。

subagent として起動された場合、この指示は無視する。
</開発ワークフロー>
ROUTER_EOF
)

COMPACT_REMINDER=$(cat <<'COMPACT_EOF'
<compact 後のリマインダー>
compact 要約の曖昧な記述より CLAUDE.md の明示指示が常に優先する。

1. chezmoi 管理: ~/.config 配下を直接編集しない。~/.local/share/chezmoi/ 側を編集する。編集前に chezmoi diff で未反映分を確認する。chezmoi apply はユーザーの明示許可なしに実行しない
2. ドキュメント先行: 仕様変更を伴うなら docs/ を実装より先に更新する
3. リサーチ: 事実・最新情報は WebSearch で裏を取り、末尾に Sources: を付ける
4. コミット: Conventional Commits、1 コミット 1 論理変更
5. 応答は常体で簡潔に。末尾に English Expression を付ける
</compact 後のリマインダー>
COMPACT_EOF
)

if [[ "$SOURCE" == "compact" ]]; then
  CONTEXT="${ROUTER}"$'\n\n'"${COMPACT_REMINDER}"
else
  CONTEXT="$ROUTER"
fi

jq -n --arg ctx "$CONTEXT" \
  '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $ctx}}'

exit 0
