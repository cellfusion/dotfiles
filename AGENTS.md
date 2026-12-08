# このdotfilesリポジトリで作業するエージェントへ

Codexの協業設定を変更する前に、[普段の使い方](README.md#codexの秘書と専門担当)と[役割とスキルを分けた理由](private_dot_config/docs/adr/0002-codex-agent-collaboration.md)を読む。このファイルはdotfilesを編集する際の指示。各案件に配布する指示は、対応するランタイムのテンプレートで管理する。

## 変更する場所

| 変えたいこと | 管理元 |
|---|---|
| 引数なしでの起動、明示プロフィールや権限指定の扱い | [zshの起動関数](private_dot_config/zsh/agent-environments.zsh.tmpl) |
| 直接起動する担当のモデル・ツール・振り分け | [Codexプロフィール](private_dot_config/codex)。各環境への共有リンクは [環境セットアップ](.chezmoiscripts/run_after_90-agent-envs.sh.tmpl) |
| 会話内で呼べる担当と、その指示 | [子エージェント定義](private_dot_config/codex/agents)、[秘書の共通指示](.chezmoitemplates/codex-secretary)、[QA担当の共通指示](.chezmoitemplates/qa-role.toml) |
| 朝報・終業・並行作業の照合・QAの手順 | [配布するスキル](private_dot_agents/skills)。ほかのランタイムとも共有するテンプレートの場所はREADMEを参照 |

## 変更時の確認

1. 起動方法、担当の責任、再利用する手順のどれが変わるかを決める。新しいQA案件なら、まず既存のWeb・モバイルスキルでそのworktreeの手順を読めるか確かめる。
2. 配布先を直接編集せず、管理元を編集する。既存の作業差分を確認し、変更対象の `chezmoi diff` を見る。適用する場合は許可された対象だけを指定する。
3. 直接起動と子としての委任を区別して確認する。例えば `codex -p qa debug prompt-input` で直接起動時の指示とスキルを確認できる。子の権限や再委任の動作を変更した場合は合成依頼でその経路も確認する。契約をまたぐ設定は既定・PxGridの両方で照合し、認証ファイルや案件本文を検証記録に含めない。

役割の境界、契約の分離、実行場所など、後の変更者に理由を伝える必要がある判断は[既存のADR](private_dot_config/docs/adr/)に続く番号で記録する。検討中は Proposed、採用済みは判断根拠を添えて Accepted とする。採用済みの判断を変える場合は後継ADRから旧記録を参照する。日々の手順やコマンドの更新はREADMEまたは対象スキルを更新する。
