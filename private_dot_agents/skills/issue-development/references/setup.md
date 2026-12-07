# 別のMacでIssue進捗を使う

chezmoiを展開すると `~/.local/share/hermes-secretary/tasks/progress.py` が入る。Codexから直接委任した作業の記録・照会にはPython 3、Git、Node.jsと、このdotfilesのCodex契約切り替え設定を使う。Rexとpersonal-agentは任意。Rex経由の依頼記録や、GitHub・看板と統合した朝報には、それぞれのサービスを用意する。

1. そのMacの `~/.local/share/hermes-secretary/tasks/rex-scope.json` に、読み書きを許可する案件名とGitHubリポジトリを登録する。初回は空の一覧が作成される。既存の登録があれば該当項目だけを追加する。APIとフロントが別なら両方を同じ案件に登録できる。
2. 対象リポジトリのworktreeで普段の `codex` を起動する。進捗ツールは現在の `CODEX_HOME` と、Gitのoriginおよびdotfilesの `launch-env.js` が選んだ契約を照合する。既定またはPxGridのCodex環境を設定して使う。
3. routerにIssue URLと実装を依頼する。次のセッションで「このIssueはどこまで？」と聞くと、同じ契約・案件の記録が読める。登録情報と進捗データベースは各端末で管理する。別の端末に展開した直後は、その端末で新しく記録した作業が照会対象になる。

登録例は次のとおり。

```json
{"sessions":[{"session":"demo","repositories":["example/api","example/front"]}]}
```

実際の案件を登録する前に合成データで試せる。二つのコマンドには同じ一時ディレクトリを使う。

```sh
trial=$(mktemp -d)
tool="$HOME/.local/share/hermes-secretary/tasks/progress.py"
python3 "$tool" --root "$trial" --sample start --project sample \
  --source https://github.com/example/sample/issues/7 --worktree "$trial" \
  --role api --summary '合成の動作確認'
python3 "$tool" --root "$trial" --sample list --project sample
```
