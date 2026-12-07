---
name: end-of-day
description: 「今日はここまで」「終業整理」の明示依頼で、朝の候補と現在の状況を照合し翌朝の再開先を返す。
---

task-coordinator が `secretary_tasks.workday_briefing(mode="end_of_day")` を使う。案件指定・合成試験には朝と同じ project・sample を渡す。朝の選定がない場合も、その場で朝報を生成して埋めない。

朝の各項目について出典を添え、分かった到達点を示す。着手・PR作成・マージ・Issue完了を別々に扱い、見えなくなった項目の完了は推測しない。完了、持ち越し、要確認を短くまとめ、翌朝最初に開くIssue・PRかローカルTODOのIDと一手を示す。手動実行のみ。作業終了の宣言をリモート更新や通知の承認として使わない。
