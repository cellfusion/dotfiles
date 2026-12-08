#!/usr/bin/env bash
# .chezmoiscripts の run_onchange スクリプトを検証する。
set -u
. "$(dirname "$0")/lib/assert.sh"

render_script() {
  chezmoi execute-template --source "$CHEZMOI_SOURCE" \
    < "$CHEZMOI_SOURCE/.chezmoiscripts/$1" 2>&1
}

homebrew_s="$(render_script run_onchange_after_00-homebrew.sh.tmpl)"
brew_s="$(render_script run_onchange_after_10-brew.sh.tmpl)"
runtimes_s="$(render_script run_onchange_after_20-runtimes.sh.tmpl)"
mise_s="$(render_script run_onchange_after_30-mise.sh.tmpl)"
ai_s="$(render_script run_onchange_after_40-ai-clis.sh.tmpl)"
cargo_s="$(render_script run_onchange_after_60-cargo.sh.tmpl)"
macos_s="$(render_script run_onchange_after_70-macos-services.sh.tmpl)"
agent_env_s="$(render_script run_onchange_after_90-agent-envs.sh.tmpl)"

# --- 全スクリプト共通 ---
for pair in "homebrew:$homebrew_s" "brew:$brew_s" "runtimes:$runtimes_s" "mise:$mise_s" \
            "ai:$ai_s" "cargo:$cargo_s" "macos:$macos_s" \
            "agent-env:$agent_env_s"; do
  name="${pair%%:*}"
  body="${pair#*:}"
  assert_contains "$body" "#!/usr/bin/env bash" "$name: shebang がある"
  assert_contains "$body" "set -eu" "$name: set -eu がある"
  assert_not_contains "$body" "{{" "$name: 未展開のテンプレート構文が残っていない"
  # Homebrew の trust store は XDG_CONFIG_HOME が指す場所に置かれる。設定しないと
  # apply が書く trust と zsh から見る trust が別のファイルになる。
  assert_contains "$body" 'XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"' \
    "$name: trust store の場所を XDG_CONFIG_HOME で固定している"
done

# --- 変更検知のハッシュが埋まっている（64 桁の hex） ---
# homebrew / runtimes / ai は「未導入のときだけ入れる」のでマニフェストを持たない。
for pair in "brew:$brew_s" "mise:$mise_s" "cargo:$cargo_s" "macos:$macos_s" \
            "agent-env:$agent_env_s"; do
  name="${pair%%:*}"
  body="${pair#*:}"
  hash_line="$(printf '%s\n' "$body" | grep -cE '^# manifest hash: [0-9a-f]{64}$' || true)"
  assert_eq "$hash_line" "1" "$name: manifest hash 行が 1 本ある"
done

# --- 全スクリプトが、飛ばさずに落ちる ---
# chezmoi は非ゼロで終わった script を entryState に記録しない。飛ばして記録される
# のではなく落ちることで、取りこぼしが次の apply で必ず再実行される。
for pair in "homebrew:$homebrew_s" "brew:$brew_s" "runtimes:$runtimes_s" \
            "mise:$mise_s" "ai:$ai_s" "cargo:$cargo_s" "macos:$macos_s" \
            "agent-env:$agent_env_s"; do
  name="${pair%%:*}"
  body="${pair#*:}"
  assert_contains "$body" 'die()' "$name: preamble の die を持っている"
  assert_contains "$body" 'prepend_path()' "$name: preamble を取り込んでいる"
  assert_not_contains "$body" 'chezmoi state delete-bucket' \
    "$name: skip の復旧手順を持たない（skip しないため）"
done

# --- homebrew ---
assert_contains "$homebrew_s" 'raw.githubusercontent.com/Homebrew/install' \
  "homebrew: 公式インストーラを使う"
assert_contains "$homebrew_s" 'NONINTERACTIVE=1' "homebrew: 非対話でインストーラを回す"
assert_contains "$homebrew_s" 'brew_env' "homebrew: brew_env で既存の導入を検出する"
# before に置くと、ここで失敗したときに nvim や zsh の設定まで配られない。
assert_contains "$homebrew_s" 'before ではなく after に置く' \
  "homebrew: after に置く理由がコメントにある"

# --- brew ---
assert_contains "$brew_s" 'brew_env' "brew: brew_env で PATH を組み立てる"
assert_not_contains "$brew_s" 'command -v brew' "brew: PATH 頼みの判定をしない"
assert_contains "$brew_s" 'brew bundle --file' "brew: brew bundle を実行する"
assert_contains "$brew_s" '$HOME/.config/install/Brewfile' "brew: 配った Brewfile を参照する"
assert_not_contains "$brew_s" "brew bundle cleanup" "brew: cleanup を実行しない"
# `brew bundle` は既定で outdated な formula の upgrade も行う。マニフェストに
# 1 行足しただけの apply が無関係な formula の再ビルドを巻き込まないよう抑止する。
assert_contains "$brew_s" '--no-upgrade' "brew: 既定の upgrade を抑止する"

# third-party は Brewfile から分け、fully-qualified 名で入れる。tap と trust が自動で
# 付くので trust store の書き込み順に依存しない。bundle の後に置くことで、ここが
# 落ちても official の導入は完了する。
assert_contains "$brew_s" '$HOME/.config/install/third-party.txt' \
  "brew: third-party のマニフェストを参照する"
assert_contains "$brew_s" 'brew install "$f"' "brew: fully-qualified 名で入れる"
assert_not_contains "$brew_s" 'brew trust' "brew: trust の明示実行に頼らない"
install_line="$(printf '%s\n' "$brew_s" | grep -n 'brew install "\$f"' | head -1 | cut -d: -f1)"
bundle_line="$(printf '%s\n' "$brew_s" | grep -n 'brew bundle --file' | head -1 | cut -d: -f1)"
if [ -n "$install_line" ] && [ -n "$bundle_line" ] && [ "$bundle_line" -lt "$install_line" ]; then
  order=after
else
  order=before
fi
assert_eq "$order" "after" "brew: third-party を brew bundle の後に入れる"

# --- mise ---
assert_contains "$mise_s" 'mise install' "mise: mise install を実行する"
assert_not_contains "$mise_s" 'command -v mise >/dev/null 2>&1 || die' \
  "mise: 判定と die が 1 行に潰れていない"
assert_contains "$mise_s" 'local_bin_env' "mise: native installer の置き場を PATH に載せる"

# --- AI CLI ---
assert_contains "$ai_s" 'https://claude.ai/install.sh' "ai: claude の native installer を使う"
assert_contains "$ai_s" 'https://chatgpt.com/codex/install.sh' "ai: codex の native installer を使う"
assert_contains "$ai_s" 'local_bin_env' "ai: native installer の置き場を PATH に載せる"
assert_not_contains "$ai_s" 'brew install' "ai: brew を使わない"

# --- cargo ---
assert_contains "$cargo_s" 'cargo install' "cargo: cargo install を実行する"
assert_contains "$cargo_s" '$HOME/.config/install/cargo-globals.txt' "cargo: 配ったマニフェストを参照する"
assert_contains "$cargo_s" 'rust_env' "cargo: CARGO_HOME/bin を PATH に載せる"
# brew の rustup は keg-only で toolchain を持たない。20-runtimes が native の
# rustup を入れるので、この回避策は要らなくなった。
assert_not_contains "$cargo_s" 'brew --prefix rustup' "cargo: brew の rustup に依存しない"

# --- macOS サービス ---
# helper のバイナリは .chezmoiignore で配布対象から外してある。新マシンでは
# ソースから作る以外に入手経路が無い。
assert_contains "$macos_s" 'brew_env' "macos: yabai/skhd を PATH に載せる"
assert_contains "$macos_s" 'make' "macos: sketchybar の helper をビルドする"
assert_contains "$macos_s" '.config/sketchybar/helpers' "macos: helper の場所を参照する"
# yabai と skhd のサービス登録は brew では行われない。--start-service が
# LaunchAgent を書く。
assert_contains "$macos_s" 'yabai --start-service' "macos: yabai のサービスを登録する"
assert_contains "$macos_s" 'skhd --start-service' "macos: skhd のサービスを登録する"
assert_contains "$macos_s" 'com.asmvik.yabai.plist' "macos: yabai の LaunchAgent を判定に使う"
assert_contains "$macos_s" 'com.koekeishiya.skhd.plist' "macos: skhd の LaunchAgent を判定に使う"
# sketchybar と borders は yabairc が起動する。ここでは触らない。
assert_not_contains "$macos_s" 'sketchybar --start-service' "macos: sketchybar は yabairc が起動する"
assert_not_contains "$macos_s" 'borders' "macos: borders は yabairc が起動する"

# SbarLua は SketchyBar formula に含まれないため、公式ソースから Lua 5.4 対応版を
# 固定コミットでビルドする。導入後の require 検証が無いと、空の bar のまま成功する。
assert_contains "$macos_s" 'https://github.com/FelixKratz/SbarLua.git' \
  "macos: 公式 SbarLua リポジトリを使う"
sbarlua_commit_prefix='437bd2031da38ccda75827cb'
sbarlua_commit_suffix='7548e7baa4aa9978'
assert_contains "$macos_s" "$sbarlua_commit_prefix" \
  "macos: Lua 5.4 対応の SbarLua コミット前半を固定する"
assert_contains "$macos_s" "$sbarlua_commit_suffix" \
  "macos: Lua 5.4 対応の SbarLua コミット後半を固定する"
assert_contains "$macos_s" 'git checkout --quiet --detach "$SBARLUA_COMMIT"' \
  "macos: 固定コミットを detached checkout する"
assert_contains "$macos_s" 'make install' "macos: SbarLua の公式 install target を実行する"
assert_contains "$macos_s" 'command -v git >/dev/null 2>&1 || die' \
  "macos: SbarLua の clone に必要な git を検証する"
assert_contains "$macos_s" '.local/share/sketchybar_lua/sketchybar.so' \
  "macos: SbarLua の共有モジュールを検証する"
assert_contains "$macos_s" '[ -f "$SBARLUA_MODULE" ] || die' \
  "macos: SbarLua の共有モジュールが無ければ失敗する"
assert_contains "$macos_s" '[ -x "$SBARLUA_MODULE" ] || die' \
  "macos: SbarLua の共有モジュールが実行可能でなければ失敗する"
assert_contains "$macos_s" 'package.cpath' "macos: Lua の cpath に SbarLua を追加する"
assert_contains "$macos_s" 'require("sketchybar")' \
  "macos: Lua 5.4 から SbarLua を require できることを検証する"
assert_contains "$macos_s" "die 'SbarLua" \
  "macos: SbarLua の失敗を die で伝える"
assert_contains "$macos_s" 'sketchybar --reload' \
  "macos: 導入済み SketchyBar に設定を再読込させる"
sbarlua_install_line="$(printf '%s\n' "$macos_s" | grep -n 'make install' | head -1 | cut -d: -f1)"
service_start_line="$(printf '%s\n' "$macos_s" | grep -n 'yabai --start-service' | head -1 | cut -d: -f1)"
reload_line="$(printf '%s\n' "$macos_s" | grep -n 'sketchybar --reload' | head -1 | cut -d: -f1)"
if [ -n "$sbarlua_install_line" ] && [ -n "$service_start_line" ] && \
   [ "$sbarlua_install_line" -lt "$service_start_line" ]; then
  sbarlua_order=before
else
  sbarlua_order=after
fi
assert_eq "$sbarlua_order" "before" \
  "macos: SbarLua をサービス起動より先に導入する"
if [ -n "$sbarlua_install_line" ] && [ -n "$reload_line" ] && \
   [ "$sbarlua_install_line" -lt "$reload_line" ]; then
  sbarlua_reload_order=before
else
  sbarlua_reload_order=after
fi
assert_eq "$sbarlua_reload_order" "before" \
  "macos: SbarLua を導入してから SketchyBar を再読込する"

# linux では中身が空になる。.chezmoi.os はテンプレート実行時の実 OS を返すため、
# テストから linux を偽装できない。展開結果ではなくテンプレートのソースを見る。
macos_src="$(cat "$CHEZMOI_SOURCE/.chezmoiscripts/run_onchange_after_70-macos-services.sh.tmpl")"
assert_contains "$macos_src" '{{ if eq .chezmoi.os "darwin"' \
  "macos: darwin 以外では中身が空になる"

# --- ビルド成果物は配布対象から外れている ---
# 成果物は destDir に生成される。ignore を外すと chezmoi が管理対象と誤認する。
ignore="$(cat "$CHEZMOI_SOURCE/.chezmoiignore")"
for b in menus/bin/menus \
         event_providers/cpu_load/bin/cpu_load \
         event_providers/memory_load/bin/memory_load \
         event_providers/network_load/bin/network_load \
         event_providers/disk_load/bin/disk_load \
         event_providers/calendar_events/bin/calendar_events \
         event_providers/spotify_events/bin/spotify_events; do
  assert_contains "$ignore" ".config/sketchybar/helpers/$b" \
    "ignore: $b を配布対象から外している"
done

# chezmoi の .chezmoiignore は destDir からの相対 target path で照合する。~/ を付けると
# パターンが一致せず ignore が無効になる（隔離環境で実測）。
assert_not_contains "$ignore" '~/' "ignore: ~/ プレフィックスを使わない（照合されない）"

# --- 同じ入力なら同じ内容に展開される（冪等性） ---
assert_eq "$(render_script run_onchange_after_00-homebrew.sh.tmpl)" "$homebrew_s" \
  "homebrew: 2 回展開しても内容が変わらない"
assert_eq "$(render_script run_onchange_after_10-brew.sh.tmpl)" "$brew_s" \
  "brew: 2 回展開しても内容が変わらない"

# --- bash の構文として妥当 ---
for pair in "homebrew:$homebrew_s" "brew:$brew_s" "runtimes:$runtimes_s" "mise:$mise_s" \
            "ai:$ai_s" "cargo:$cargo_s" "macos:$macos_s" \
            "agent-env:$agent_env_s"; do
  name="${pair%%:*}"
  body="${pair#*:}"
  err="$(printf '%s\n' "$body" | bash -n 2>&1 || true)"
  assert_eq "$err" "" "$name: bash -n が通る"
done

# --- 番号が一意である ---
# chezmoi はスクリプトをファイル名順に実行する。同じ番号が 2 本あると実行順が
# 番号の後ろの語に決まってしまい、tools.md が「00 / 20 / 40」のように番号だけで
# 指している記述もどちらを指すのか分からなくなる。
nums="$(ls "$CHEZMOI_SOURCE/.chezmoiscripts/" | sed -n 's/^run_onchange_after_\([0-9][0-9]\)-.*/\1/p' | sort)"
dupes="$(printf '%s\n' "$nums" | uniq -d | tr '\n' ' ' | sed 's/ $//')"
assert_eq "$dupes" "" "run_onchange スクリプトの番号が一意である"

# Preserve personal project settings while upgrading the shared Worktrunk defaults.
worktrunk_status=0
python3 -B - "$CHEZMOI_SOURCE" <<'PY' || worktrunk_status=$?
import os, subprocess, sys, tempfile, tomllib
from pathlib import Path

script = Path(sys.argv[1]) / 'private_dot_config/worktrunk/modify_config.toml'
fixture = tempfile.TemporaryDirectory()
ghq = Path(fixture.name) / 'ghq'
ghq.write_text('#!/bin/sh\n[ "$1" = root ] && printf "%s\\n" "$TEST_GHQ_ROOT"\n')
ghq.chmod(0o755)
env = dict(os.environ, PATH=fixture.name + os.pathsep + os.environ['PATH'],
           TEST_GHQ_ROOT='/worktrunk-test/ghq')
original = '''worktree-path = "~/.herdr/worktrees/{{ repo }}/{{ branch | sanitize }}"

[projects."github.com/example/private".pre-start]
install = "printf private"
'''
def render(value, **overrides):
    result = subprocess.run([sys.executable, str(script)], input=value, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True,
                            env=dict(env, **overrides))
    return result.stdout
first = render(original)
config = tomllib.loads(first)
assert config['projects']['github.com/example/private']['pre-start']['install'] == 'printf private'
assert config['pre-switch'] == 'worktree-lifecycle check'
assert config['pre-start'] == 'worktree-lifecycle start'
assert config['pre-remove'] == 'worktree-lifecycle check'
assert config['remove']['delete-branch'] is False
assert config['worktree-path'] == (
    '~/worktrees/{% set root = "/worktrunk-test/ghq/" %}'
    '{% if repo_path[:root|length] == root %}{{ repo_path[root|length:] }}'
    '{% else %}{{ repo_path }}{% endif %}/{{ branch }}'
), config['worktree-path']
assert render(first) == first
assert tomllib.loads(render(original, TEST_GHQ_ROOT=''))['worktree-path'] == (
    '~/worktrees/{{ repo_path }}/{{ branch }}'
)
custom = 'worktree-path = "/private/custom/{{ branch }}"\n[remove]\ndelete-branch = false\n'
preserved = tomllib.loads(render(custom))
assert preserved['worktree-path'] == '/private/custom/{{ branch }}'
assert preserved['remove']['delete-branch'] is False
for invalid in ('pre-start = "echo custom"\n', '[remove]\ndelete-branch = true\n',
                '# chezmoi-worktrunk-managed-begin\n'):
    result = subprocess.run([sys.executable, str(script)], input=invalid, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    assert result.returncode != 0 and not result.stdout
PY
assert_eq "$worktrunk_status" 0 'Worktrunk: preserve private project config and update defaults idempotently'

codex_pstack_template="$CHEZMOI_SOURCE/.chezmoiscripts/run_after_46-codex-pstack.sh.tmpl"
codex_pstack_default="$(chezmoi execute-template --source "$CHEZMOI_SOURCE" \
  --config /dev/null --config-format toml < "$codex_pstack_template")"
assert_eq "$?" 0 'Codex: pstack provisioner renders without private environment data'
assert_eq "$(printf '%s\n' "$codex_pstack_default" | grep -c '^install_pstack ')" 1 \
  'Codex: pstack provisioner defaults to one home'
codex_pstack_s="$(chezmoi execute-template --source "$CHEZMOI_SOURCE" \
  --config /dev/null --config-format toml \
  --override-data '{"environments":[{"session":"personal","agents":["codex"]},{"session":"claude-only","agents":["claude"]},{"session":"studio","agents":["claude","codex"]}]}' \
  < "$codex_pstack_template")"
assert_eq "$?" 0 'Codex: pstack provisioner renders with synthetic environment data'
codex() {
  printf '%s: %s\n' "${CODEX_HOME##*/}" "$*" >&2
  case "$*" in
    'plugin marketplace list --json')
      if [ "${CODEX_HOME##*/}" = codex ]; then
        printf '%s\n' '{"marketplaces":[]}'
      else
        printf '%s\n' '{"marketplaces":[{"name":"pstack-claude"}]}'
      fi
      ;;
    'plugin marketplace add michael-denyer/pstack-claude') ;;
    'plugin add pstack@pstack-claude')
      local manifest_dir="$CODEX_HOME/plugins/cache/pstack-claude/pstack/test/.codex-plugin"
      mkdir -p "$manifest_dir"
      touch "$manifest_dir/plugin.json"
      ;;
    *) return 1 ;;
  esac
}
codex_pstack_calls="$(
  set -eu
  XDG_CONFIG_HOME="$(mktemp -d)"
  export XDG_CONFIG_HOME
  trap 'rm -rf -- "$XDG_CONFIG_HOME"' EXIT
  export -f codex
  printf '%s\n' "$codex_pstack_s" | bash 2>&1
  printf '%s\n' "$codex_pstack_s" | bash 2>&1
)"
assert_eq "$?" 0 'Codex: pstack provisioner completes in both homes'
assert_eq "$codex_pstack_calls" 'codex: plugin marketplace list --json
codex: plugin marketplace add michael-denyer/pstack-claude
codex: plugin add pstack@pstack-claude
codex_studio: plugin marketplace list --json
codex_studio: plugin add pstack@pstack-claude' 'Codex: pstack provisioner installs once per configured Codex home'

assert_summary
