# CodexからTask Masterを使う

普段のworktreeで `codex` を起動し、GitHub IssueのURLと実装依頼を渡す。引数付きで始めるなら `codex -p request-router "Issueの実装依頼"` を使う。要件整理やPRDによる分解を先に進めるときは `codex -p design` を使う。どちらも対象リポジトリのworktreeで起動する。

| プロフィール | Task Masterで扱う操作 |
| --- | --- |
| `request-router` | タスクの照会、明示したタイトルと説明による登録、担当別のサブタスク、状態や進捗の更新 |
| `design` | 通常の操作に加え、合意済みPRDの取り込み、必要に応じたタスク案の分解。モデルを使う操作は実行前に人間が承認する |

この構成は Task Master 0.43.1 を使う。Task Masterのタスクが状態の正本になる。GitHub Issueを受入条件の出典とし、実際の実装とレビューはCodexの既存担当が行う。ルーターは同じIssueのタスクを再利用し、担当が分かれる場合は担当範囲をサブタスクで管理する。

Task Masterの保存先は `~/.local/share/task-master/projects/` のリポジトリ別ディレクトリに置く。Task Masterの実行用ホームは `~/.local/share/task-master/runtime/` に分け、利用者のTask Master認証と切り離す。同じGitリポジトリのlinked worktreeや既定・PxGridは保存先を共有する。独立したクローンは別の保存先になる。操作はローカルMCPを通す。PRDや他のファイルを扱うときも、現在のworktreeを基準にする。保存先はCodexのシェルからアクセスを制限している。

初回はNode.jsとnpmが必要。MCPはバージョンを固定したTask Masterを起動する。最初のツール呼び出しではnpmのパッケージ取得が発生しうる。通常のタスク追加では、Issueから用意したタイトルと説明を明示する。PRD解析やモデルによる分解は、設計用セッションで利用者が使うモデルとデータ送信を確認した上で選ぶ。設計用MCPに限り、ホスト環境で設定したOpenAI・AnthropicのAPIキーまたはCodex環境を利用できる。使うモデルは対象のTask Masterプロジェクトで設定する。PRDから作るタスクは既存の一覧に追記する。生成後に応答が途切れたら、再実行の前に一覧を確認する。採用するタスクだけに `update_task_metadata` でIssue URLを関連づける。設計で一つのIssueに複数タスクを関連づけた場合、実装依頼では対象タスクIDか担当範囲を指定する。

## 受け入れ確認

1. 同じテストリポジトリの二つのworktreeでルーターを起動し、同じIssueのタスクIDを照会する。
2. 別々のサブタスクの状態を更新し、両方の更新が残ることを確認する。同じIssueの登録をやり直した場合は同じタスクを返すことを確認する。
3. Codexを閉じ、新しいセッションでIssueを照会する。保存された報告と実際の稼働状況を区別して返すことを確認する。
4. 通常起動ではPRD解析ツールが表示されず、`codex -p design` では表示されることを確認する。
