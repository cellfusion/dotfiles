# Dotfiles

## Setup

```bash
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply cellfusion
```

これ 1 本で chezmoi が入り、リポジトリが clone され、`chezmoi apply` まで走る。
init 時に yabai / skhd / SketchyBar を環境ごとに個別に選ぶ（既定はすべて使用）。
選ばなかったツールはインストール・設定配布・サービス登録を行わない。
SketchyBar を使い yabai を使わない場合は、Homebrew のサービスとして起動する。
既に導入済みのツールやサービスは選択を変更しても自動削除・停止されない。
apply の中で Homebrew の導入、Brewfile の適用、ランタイムの導入、AI CLI の導入、
選択時のみ SketchyBar helper のビルド、選択したサービスの登録が順に実行される。

Homebrew の導入と cask のインストールで、sudo のパスワードを複数回聞かれる。

apply のあとに手でやることが 4 つある。手順は
[Tool Inventory](docs/tools.md) の「apply 後に手でやること」にある。

マニフェストを手で回すこともできる。実行するのはインストールだけで、既に入っている
ものの upgrade は行わない。

```bash
brew bundle --file ~/.config/install/Brewfile --no-upgrade
```

### Rex のコマンドパレット

Rex を導入済みのホストで、起動項目だけを反映する。

```bash
chezmoi apply ~/.config/rex/init.lua
rex config reload
```

Rex で `⌘⇧P` を押し、起動する項目を検索する。

| 項目 | 動作 |
| --- | --- |
| `Open Neovim` | 今のペインの右に縦分割して開く |
| `Open LazyGit` | フローティングペインで開く |
| `Open gh-dash` | フローティングペインで開く |
| `Review Commits in Tuicr` | フローティングペインでレビュー対象の選択画面を開く |
| `Review Working Tree in Tuicr` | フローティングペインで未コミット差分を直接開く |
| `Review PR or MR in Tuicr…` | フローティングペインで番号または URL を入力して PR または MR を開く |
| `Request File Edit in Tuicr…` | 現在の Git worktree から `tv files` で 1 ファイルを選び、行コメントを OMP に渡す |

元のペインの作業ディレクトリを引き継ぐ。取得できない場合、ファイル修正の依頼は起動せず、ほかの項目はホームから起動する。
ツールは Rex サーバー側にインストールしておく。`gh-dash` で PR や Issue を表示するには GitHub の認証が必要。

`Request File Edit in Tuicr…` では、`Enter` で選んだファイルを Tuicr で開く。
`c` で行コメント、`v` で範囲を選んで `c` で範囲コメントを付ける。
`ZZ` で確定すると、同じ worktree の新しい OMP セッションに今回のコメントを渡す。
ファイル選択中の `Esc`、Tuicr の `ZQ`、コメントなしの終了では OMP を起動しない。
レビュー中に対象ファイルが変わった場合は、開き直してコメントを付ける。
OMP がエラーで終了した場合は、コメントの書き出し先を端末に表示する。

## Main Tools

| Category | Tool | Description |
|----------|------|-------------|
| Dotfiles | [chezmoi](https://github.com/twpayne/chezmoi) | Dotfiles manager |
| Terminal | Rex | Terminal sessions and panes |
| Editor | [Neovim](https://neovim.io/) (LazyVim) | Primary editor |
| Git | [lazygit](https://github.com/jesseduffield/lazygit) | Terminal UI for git |
| Pull Requests and Issues | gh-dash | GitHub pull request and issue dashboard |
| Review | Tuicr | Interactive diff review |
| Worktrees | [Worktrunk](https://worktrunk.dev/) | Git worktree management |
| Finder | [television](https://github.com/alexpasmantier/television) | Fuzzy finder (tv) |
| Window Manager | OmniWM | Tiling window manager (macOS) |
| AI | [Pi](https://pi.dev/) / OMP / [Claude Code](https://claude.ai/code) / Codex | Pi is the default for new top-level coding agent sessions |

Rex のコマンドパレットから Neovim、LazyGit、gh-dash、Tuicr を開く。
通常の委譲は現在のエージェント内で行い、書き込み先を分ける必要がある場合は Worktrunk で別の worktree を作る。
エージェントに PR レビューを依頼する場合は、Codex で `$pr-review <番号またはURL>` を使う。

OMP のデフォルト設定は `private_dot_omp/agent/private_config.yml` から
`~/.omp/agent/config.yml` へ共有する。プロファイル固有の認証、モデル設定、履歴、DB は共有しない。
通常の `omp` 起動は Claude／Codex の環境切替から独立している。
OMP の開発ワークフローは pstack を既定とする。chezmoi は `~/.omp/pstack-models.md` を配布し、
OMP が導入済みなら `chezmoi apply` 時に `default` と `pxgrid` のそれぞれに、
未導入の pstack プラグインをインストールする。`pxgrid` の `skills.manualSkills` は
`default` と同じ値にそろえ、プロファイル間の手動スキル設定を統一する。

Codex が導入済みなら、chezmoi は設定済みの各 Codex 環境に未導入の pstack をインストールする。
原因が不明な不具合や、影響の大きい設計判断には `pstack:poteto-mode` を使う。変更ファイル数だけで手順を決めない。

常時読み込む判断原則は [共通 `AGENTS.md` テンプレート](.chezmoitemplates/agent-instructions/common.md) で管理する。
技術選定、worktree でのコミット・統合、詳しい技術説明の手順は、それぞれ `technical-decision-making`、
`worktree-workflow`、`engineering-communication` を必要なときに読み込む。
構成を分けた理由は[エージェント指示の ADR](docs/adr/0007-engineering-agent-principles.md)を参照。

共有エージェントスキルは `.chezmoitemplates/agent-skills/` で管理し、Codex / OMP 用と
Claude 用に展開する。明確な依頼は必要な調査の後に実装し、同じ対象・条件の検証結果は
再利用する。ブランチの統合や削除は、依頼された場合だけ実施する。

`review-bundle` はコミット間の差分に加え、指定したファイルの未コミット変更も固定して
レビューできる。未コミットの対象はファイル単位で指定し、無関係な変更を含むファイルは
分離できるまで選ばない。作業ツリーのレビューのためにコミットする必要はない。

## Codexの秘書と専門担当

案件のworktreeで引数なしの `codex` を実行すると、既定・PxGridのどちらでも `request-router` が窓口になる。「この変更をQAして」「前回どこまで進んだ？」のように依頼すると、ルーターが対象と期待する結果を整理して担当を選ぶ。担当を決めて始めたい場合は、例えば `codex -p qa` で直接起動できる。

| 依頼 | 担当と使う情報 |
|---|---|
| 「今日、何から始める？」 | `$morning-brief`。統括秘書（`executive-secretary`）がタスク担当（`task-coordinator`）に一度集計を依頼し、最大3件に理由・出典・最初の一手を添える。 |
| 「いま誰が何をしている？」 | 開発依頼受付（`development-dispatcher`）が `$secretary-parallel-work` でRexのペイン・worktree・依頼IDを照合する。状態照会だけで新しい依頼を送らない。 |
| 「この判断をした経緯は？」 | 案件履歴担当（`project-historian`）が許可されたHindsightの記憶を調べ、元の案件と出典を返す。 |
| 「今日はここまで」 | 手動の `$end-of-day`。タスク担当がその日の朝の選定と現在の状態を照合し、持ち越しと翌朝の再開先を返す。 |
| 「この画面をQAして」 | `qa` がブラウザなら `$qa-web`、インストールするアプリなら `$qa-mobile` を使い、対象worktreeの開発手順で検証する。 |

横断朝報は平日9時（日本時間）に、macOSのlaunchdからRexの `personal-agent` セッションに新しいCodexを起動し、手動と同じ `$morning-brief` を渡す。案件の実装は各worktreeで続ける。ルーターは開発用のサンドボックスとAuto-reviewで起動する。Issueタスクと進捗はTask Masterへ記録し、PRDからタスク案を作るときは `codex -p design` を使う。担当に渡す作業範囲、案件データの共有、外部送信の可否は依頼ごとに扱う。

Task Masterの使い方は[Issue開発のセットアップ](private_dot_agents/skills/issue-development/references/setup.md)を参照。権限の切り替え、linked worktree、動作確認は[Codex CLIの権限設定](docs/codex-permissions.md)を参照。設計意図は[協業構成のADR](docs/adr/0002-codex-agent-collaboration.md)、変更箇所と検証手順は[リポジトリのエージェント向け指示](AGENTS.md)を参照。

## Documentation

- [Keybindings Cheat Sheet](docs/keybindings.md) —
  skhd / Ghostty / Herdr / Neovim / zsh / lazygit のキーバインド一覧。
  層をまたいで奪われるキーもここにまとめてある。
- [Tool Inventory](docs/tools.md) —
  使っているツールの一覧と導入経路、削除候補。
