---
name: secretary-parallel-work
description: 案件内で並行するRex作業を照合し、担当・本人の回答待ち・完了報告を確認する。
---

「Denkaで何が動いている？」など、指定案件の作業状況には `secretary_rex.rex_activity(session=...)` を使う。窓口は development-dispatcher。現在のタスクを聞かれただけなら、依頼の作成や再送をしない。

同じリポジトリ・Issueでもペインとworktreeが違えば別の作業として示す。各件に確認時刻、session / tab / pane、worktree、判明した元Issue・依頼ID、状態の根拠を添える。会話本文やターミナル全文は出さない。受領後の作業、本人への質問、完了報告を区別し、プロセス名・ブランチ名だけでは活動状態を決めない。完了報告とGitHubのマージは別々に扱う。
