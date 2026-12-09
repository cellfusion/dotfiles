# Codex CLIの権限設定

macOSのCodex CLI 0.174.0で、設定済みのCodex環境で同じPermission Profilesと起動プロフィールを使う。`chezmoi apply` の環境セットアップが、既定環境の管理済みプロフィールへ各環境から相対リンクを作る。起動時の `agent` は案件に応じて `CODEX_HOME` を選ぶ。認証、履歴、MCP（Model Context Protocol）、Hooks、信頼済みプロジェクトは各環境の設定を使う。環境選択を経由しない `CODEX_HOME` 未設定の直接起動は、別の `~/.codex` を使う。

| 起動 | Permission Profile | 承認 |
| --- | --- | --- |
| `codex "依頼"`、`codex exec ...` | `development`。対象ワークスペース、開発用キャッシュ、パッケージ取得用ホスト | `on-request` とAuto-review |
| 引数なしの `codex`、`codex -p request-router` | `development`。通常のルーターを起動する | `on-request` とAuto-review |
| `codex -p design` | `development`。設計とTask MasterのPRD解析・分解用 | `on-request` と人間による承認。通常のタスク管理は承認なし |
| `codex -p research` | `research`。シェルは読み取り専用で通信なし | `never` |
| `codex -p integration`、`codex -p qa` | `integration`。開発用の権限にローカル試験用の待ち受けとループバック接続を追加 | `on-request` と人間による承認 |
| `codex -p maintenance` | `maintenance`。開発用と同じ範囲で開始し、ツール更新の追加権限を個別に承認 | `on-request` と人間による承認 |

`-p` は `$CODEX_HOME/<name>.config.toml` を重ねる設定プロフィール。Permission Profileを一時指定する場合は `codex -c 'default_permissions="research"' -a never "調査の依頼"`、サンドボックス単体を試す場合は `codex sandbox -P research -C "$PWD" -- /usr/bin/true` を使う。旧 `--sandbox` や `--approve-for-me` は別の権限指定を伴うため、この構成では設定ファイルで選ぶ。再開済みのスレッドには権限が保存される場合がある。切り替えるときは新規起動で確認する。

既定環境では、存在する `~/Workspaces` と `~/worktrees` を信頼する。配下に別の Git リポジトリがある場合は、そのリポジトリのメイン checkout を一度信頼する。同じリポジトリから作る linked worktree は、同じ `CODEX_HOME` でメイン checkout の信頼を使う。個別に保存した信頼設定は引き継ぐ。

Task Masterのデータはリポジトリ単位で `~/.local/share/task-master/projects/` に置く。エージェントのシェルにはこのディレクトリの読み書きを許可せず、ルーターと設計用プロフィールからローカルMCPで操作する。MCPの呼び出しはシェルの権限制御とは別に扱われる。

## Gitとlinked worktree

通常のチェックアウトでは、Codexで `git status`、`git diff`、`git add` を実行できる。署名鍵が `~/.ssh` にある場合は、利用者が同じworktreeを開いた通常の端末で署名付きコミットを作る。[Codexで準備した変更に署名する](git-signing.md#codexで準備した変更に署名する)

リポジトリ内に新しいworktreeを作成できる。別のパスに作る場合は、承認した作成先を指定する。linked worktreeからは共有Gitディレクトリのオブジェクトと参照、worktree固有ディレクトリのインデックスとHEADを書き換える必要がある。設定とフックを読み取り専用のままにして両方を追加する例を以下に示す。コマンドは、作業対象として信頼したlinked worktreeで利用者が実行する。

```sh
common=$(git rev-parse --path-format=absolute --git-common-dir)
gitdir=$(git rev-parse --absolute-git-dir)
git_permissions=$(python3 - "$common" "$gitdir" <<'PY'
import json
import sys
from pathlib import Path

common, worktree = (Path(arg).resolve(strict=True) for arg in sys.argv[1:])
if common == worktree or not worktree.is_relative_to(common / "worktrees"):
    raise SystemExit("linked worktree のGitディレクトリを確認できません")
access = {common: "write", worktree: "write", common / "hooks": "read", common / "config": "read"}
entries = (f"{json.dumps(str(path), ensure_ascii=False)} = {json.dumps(mode)}" for path, mode in access.items())
print("permissions.development.filesystem={ " + ", ".join(entries) + " }")
PY
) && codex -c "$git_permissions"
```

パス指定は、同じリポジトリの参照やオブジェクトに影響する。並列作業では別ブランチを使い、共有ブランチの履歴変更は利用者に確認する。SSH鍵の直接読み取りは拒否する。HTTPSでGitの認証が必要な場合は、対象リポジトリと操作に権限を絞った認証ヘルパーを使う。

### GitHubの公開リポジトリをHTTPSで読む

`github.com` を直接指定するSSHリモートで `Host key verification failed` が出たときは、公開リポジトリの `git fetch` と `git ls-remote` をHTTPSで実行できる。`origin` のSSH URLと同じリポジトリのHTTPS URLを指定する。URLの置き換えはそのコマンドに限り、既存の参照設定を引き継ぐ。

```sh
ssh_url='git@github.com:OWNER/REPO.git'
https_url='https://github.com/OWNER/REPO.git'
GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false \
  git -c credential.helper= -c "url.$https_url.insteadOf=$ssh_url" \
  fetch --dry-run --no-write-fetch-head --no-recurse-submodules origin
```

リモートのHEADだけを確認する場合は、最後の行を `ls-remote --exit-code origin HEAD` に置き換える。非公開リポジトリの読み取りとpushには、対象リポジトリで承認された認証経路を使う。

## CLIの認証と接続

- Codexの共通設定は、GitHub CLI の設定先やトークン環境変数を書き換えない。認証ファイルの読み取りは権限設定で制限する。認証が必要な操作には、対象リポジトリと操作に権限を絞った認証経路を使う。
- npmとpnpmの設定先は各ツールの設定に従う。開発プロファイルでは既存の pnpm ストアへの書き込みを許可する。非公開パッケージを取得する場合は、対象レジストリに権限を絞った認証を使う。
- macOSでは、通常のCodexセッションから `rex whoami` や `rex ls` でローカルRexサーバーに接続できる。[Rexへの接続と確認](#rexへの接続と確認)
- Dockerのクライアントだけを確認する場合は、空の一時ディレクトリを `docker --config` に指定して `--version` を実行する。`docker version` でサーバーも確認するには、対象のDockerデーモンが起動していて、接続先にアクセスできる環境が必要になる。

### Rexへの接続と確認

macOSの `development` は、ローカルRexの `~/Library/Application Support/rex/server.sock` への接続を許可する。`research` ではこのソケットへの接続を許可しない。他のOSや既存のファイル・ネットワークの許可範囲には変更がない。

このソケットに接続できるプロセスは、同じRexアカウントのセッションを読み取り、Rex経由でコマンドを実行できる。Codexの承認はソケット上の操作ごとには入らない。[Rex接続の設計判断](adr/0005-codex-rex-cli.md)

接続許可は各環境の基底 `config.toml` に入る。通常の端末で `chezmoi diff` を確認してから、既定環境の設定を適用する。

```sh
chezmoi apply --exclude=scripts "$HOME/.config/codex/config.toml"
```

PxGridなどの追加環境も更新する場合は、同じ端末で環境セットアップを実行する。このスクリプトは、設定済みの追加環境をまとめて更新する。

```sh
chezmoi apply --include=scripts "$HOME/.chezmoiscripts/90-agent-envs.sh"
```

Rexサーバーが起動している状態で、新規Codexセッションを対象環境の `development` で開き、そのシェルで次を実行する。どちらも終了コード `0` なら、本人の接続情報とセッション一覧を取得できている。標準出力は捨てる。

```sh
rex --autostart=false whoami >/dev/null
rex --autostart=false ls >/dev/null
```

適用後の新規セッションでも `Operation not permitted` が出る場合は、実効プロファイルと管理ネットワーク要件を確認する。Codex 0.174.0では、管理側がUnixソケット一覧を指定すると、その一覧がローカルプロファイルの一覧に優先する。[Codex 0.174.0の設定処理](https://github.com/openai/codex/blob/rust-v0.174.0/codex-rs/core/src/config/network_proxy_spec.rs#L641-L648)

## 承認と強制範囲

| 区分 | 適用 |
| --- | --- |
| Automatic | シェルのワークスペース書き込み、テスト、依存取得、許されるローカルGit操作。MCPやHooksには個別の承認・信頼設定がある。 |
| Auto-reviewed | 開発セッションで必要になった権限昇格、Rulesの `prompt`、レビュー対象になる未登録ホスト。判定次第でサンドボックス外実行や接続の例外が発生する。 |
| Human-required | 統合・メンテナンス用セッションで承認対象になった操作。利用者の変更の破棄、共有履歴の書き換え、機密データの外部送信、本番変更はAGENTS.mdで明示同意を求める。ルールで禁止したコマンドが必要なときは利用者が別の端末で行う。 |
| Forbidden | マッチした `forbidden` は拒否する。対象には `sudo`、ディスク消去、`chezmoi apply`、Gitの強制pushの一般的な書式、`git reset --hard`、`git clean`、Terraform apply/destroy、Wrangler deploy、Kubernetesの主要な変更、Docker pruneが含まれる。 |

Rulesは `$CODEX_HOME/rules/default.rules` の管理ブロックにセキュリティ、Git、インフラの順で置く。管理ブロックの外に Codex が保存した承認ルールは次回適用時も保持する。通常処理はサンドボックス内で通し、複数の規則が一致すると厳しい判定が優先される。信頼済みプロジェクトのRulesや別のルールファイルも読み込まれる。Rulesは先頭からの引数照合なので、オプションの位置、別名、実行パス、パッケージスクリプトやシェルの間接実行で同じ処理を網羅できない。

ユーザーの `.rules` の `prompt` は設定された承認者に渡る。0.174.0の `codex execpolicy check` は `prompt-user` を拒否した。管理者の `/etc/codex/requirements.toml` には `prompt-user` があり、対象コマンドに人間の承認を要求できる。厳格なAuto-reviewが必須のセッションでは、この要求自体が拒否される。管理者設定はこの構成に含めない。AGENTS.mdとAuto-reviewによる文脈判断には、サンドボックス・管理者ポリシー・本番側の認証境界による強制と異なる限界がある。

## ファイルとネットワークの追加

- プロファイルの管理元は `.chezmoitemplates/codex-permissions.toml`。依存取得用のGitHub、npm/Bun、Cargo、PyPI、Go、Dartのホストを指定する。Homebrewの共有インストール先やFlutter SDKの全体に恒久書き込みを付けず、メンテナンス時に必要なパスを特定する。
- 依存取得がキャッシュで止まる場合は、ワークスペース内の一時キャッシュを優先する。永続キャッシュを追加する場合は実パスを確認し、必要なキャッシュだけに書き込みを許す。共有キャッシュは同じユーザーの他のワークスペースからも使われる。
- 統合先をセッション単位で追加する例は `codex -p integration -c 'permissions.integration.network.domains={"api.staging.example.com"="allow"}' "統合試験"`。登録外ホストはプロキシが止める。ただし通常のCLIセッションでは未登録ホストが承認に回る場合がある。対象ホストを明示的に `deny` にすると、プロキシ経由の例外承認を止められる。ホスト単位の判定はHTTPS内の操作や送信内容を区別しない。
- `integration` のローカル待ち受け許可は、到達可能なホスト内サービスとプロキシの追加のプライベートIP検査にも影響する。ローカルHTTP試験が必要な場合だけ選ぶ。アカウントごとの本番アクセスはサービス側で分離する。
- 標準の読み取り範囲にはホーム、他プロジェクト、システム、ツール本体が含まれる。よく使う認証ファイルとワークスペース内の `.env`、`.env.*`、`.envrc` はシェルからの直接読み取りを拒否する。Codex本体やプラグイン、MCP・Hooks、許可されたサンドボックス外コマンド、継承された環境変数にはそれぞれ別の境界がある。対象プロジェクトやデータを厳格に分離する場合は別のOSアカウントまたは環境を使う。

## 検証・ロールバック

`chezmoi cat` でレンダリングし、`codex sandbox -P` で一時リポジトリを検証する。Rulesは `codex execpolicy check -r <rules> -- <argv...>` で判定だけを確認できる。変更後は `chezmoi diff` を確認し、利用者の許可を得て対象だけを適用する。

この変更のバックアップは `~/.local/state/codex-permissions-backups/` の実行ディレクトリにある。個別の場所は実行結果を参照。復元する場合はバックアップの `source/` と `manifest.json` を参照し、影響する管理元だけを今回の変更前に戻す。適用後に復元する場合は、対象を確認して再適用するか、利用者が `live/` のバックアップを使う。新設のプロフィールはマニフェストと変更一覧を基に整理する。後から編集したファイルがある場合は、現在の変更を退避してから差分を取り込む。
