# macOSの通常のCodexセッションからRexに接続する

- Status: Accepted
- Date: 2026-12-08
- Basis: 利用者が、起動プロフィールを追加で選ばず、通常の `codex` でRex CLIを直接使うよう依頼した。

## 背景

[Codexの通常起動をワークスペース単位で制限したとき](0003-codex-permissions.md)、Rexのクライアントは起動できたが、ローカルサーバーへの接続が拒否された。Rexはセッションの照会とコマンドの実行に同じ制御ソケットを使う。

## 決定

macOSの `development` に、ローカルRexの `~/Library/Application Support/rex/server.sock` への接続許可を追加する。通常の `codex` は引き続き `development` を選ぶ。`research`、他のOS、既存のファイル・ネットワークの許可範囲は変更しない。

この接続許可はシェル内のプロセスに適用される。ソケットを使うプロセスは、同じRexアカウントのセッションを読み取り、Rexでコマンドを実行できる。Rexのサブコマンドやセッションごとに権限を絞れる接続方法が導入された場合は、許可範囲を見直す。
