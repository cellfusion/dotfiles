#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

mkdir "$scratch/renderers"
chezmoi execute-template --source "$root" --destination "$scratch/home" \
  < "$root/private_dot_config/codex/modify_private_config.toml.tmpl" > "$scratch/renderers/primary"
chezmoi execute-template --source "$root" --destination "$scratch/home" \
  '{{ includeTemplate "codex-merge-permissions-command" . }}' > "$scratch/renderers/secondary"
chezmoi execute-template --source "$root" '{{ includeTemplate "codex-request-router.toml" . }}' > "$scratch/request-router.config.toml"

chezmoi_home="$(chezmoi execute-template --source "$root" '{{ .chezmoi.homeDir }}')"
chezmoi_os="$(chezmoi execute-template --source "$root" '{{ .chezmoi.os }}')"
python3 - "$scratch" "$chezmoi_home" "$chezmoi_os" <<'PY'
import os
from pathlib import Path
import subprocess
import sys
import tomllib

scratch, chezmoi_home = map(Path, sys.argv[1:3])
chezmoi_os = sys.argv[3]
router = tomllib.loads((scratch / 'request-router.config.toml').read_text())
assert router['default_permissions'] == 'development'

for renderer in sorted((scratch / 'renderers').iterdir()):
    def render(source):
        return subprocess.run(['bash', str(renderer)], env=os.environ | {'HOME': str(scratch / 'home')},
                              input=source, text=True, check=True, capture_output=True).stdout

    plain = render('model = "gpt-6.2-sol"\n')
    config = tomllib.loads(plain)
    assert 'shell_environment_policy' not in config, renderer.name
    assert config['model'] == 'gpt-6.2-sol', renderer.name
    assert 'model' not in tomllib.loads(render('')), renderer.name
    assert tomllib.loads(render(plain)) == tomllib.loads(plain), renderer.name
    assert config['default_permissions'] == 'development', renderer.name
    permissions = config['permissions']
    assert config['features']['network_proxy'] is True, renderer.name
    assert (config['features'] | router.get('features', {}))['network_proxy'] is True, renderer.name
    assert permissions['development']['network']['enabled'] is True, renderer.name
    assert permissions['research']['filesystem']['~/.config/aws/credentials'] == 'deny', renderer.name
    assert 'rex' not in permissions, renderer.name
    assert 'unix_sockets' not in permissions['research'].get('network', {}), renderer.name
    rex_socket = str(chezmoi_home / 'Library/Application Support/rex/server.sock')
    expected_sockets = {rex_socket: 'allow'} if chezmoi_os == 'darwin' else {}
    assert permissions['development']['network'].get('unix_sockets', {}) == expected_sockets, renderer.name
    assert not any(profile.get('network', {}).get('dangerously_allow_all_unix_sockets') for profile in permissions.values())

    legacy_gh_config = render('''
[shell_environment_policy.set]
GH_CONFIG_DIR = "/var/empty"
GH_TOKEN = ""
GITHUB_TOKEN = ""
GH_ENTERPRISE_TOKEN = ""
GITHUB_ENTERPRISE_TOKEN = ""
GH_NO_UPDATE_NOTIFIER = "1"
GH_TELEMETRY = "0"
npm_config_store_dir = "~/.local/share/pnpm/store"
npm_config_userconfig = "/dev/null"
EXAMPLE = "keep"
''')
    assert tomllib.loads(legacy_gh_config)['shell_environment_policy']['set'] == {'EXAMPLE': 'keep'}, renderer.name
    assert render(legacy_gh_config) == legacy_gh_config, renderer.name

    explicit = render('''
model = "gpt-6.2-sol"
[shell_environment_policy]
inherit = "core"
[shell_environment_policy.set]
EXAMPLE = "keep"
"GH_CONFIG_DIR" = "/private/tmp/explicit-gh-config"
NPM_CONFIG_USERCONFIG = "/private/tmp/explicit-npmrc"
[features]
''')
    policy = tomllib.loads(explicit)['shell_environment_policy']
    assert policy['inherit'] == 'core', renderer.name
    assert policy['set'] == {
        'EXAMPLE': 'keep',
        'GH_CONFIG_DIR': '/private/tmp/explicit-gh-config',
        'NPM_CONFIG_USERCONFIG': '/private/tmp/explicit-npmrc',
    }, renderer.name

    inline = render('''
[shell_environment_policy]
set = { EXAMPLE = "keep" }
''')
    assert tomllib.loads(inline)['shell_environment_policy']['set'] == {'EXAMPLE': 'keep'}, renderer.name

    dotted = render(' "shell_environment_policy" . inherit = "core"\n')
    assert tomllib.loads(dotted)['shell_environment_policy'] == {'inherit': 'core'}, renderer.name
    dotted_set = render('shell_environment_policy . "set" . EXAMPLE = "keep"\n')
    assert tomllib.loads(dotted_set)['shell_environment_policy']['set'] == {'EXAMPLE': 'keep'}, renderer.name

    quoted = render('''
["shell_environment_policy.set"]
EXAMPLE = "keep"
[ "shell_environment_policy" . "set" ]
ANOTHER = "keep"
''')
    config = tomllib.loads(quoted)
    assert config['shell_environment_policy.set'] == {'EXAMPLE': 'keep'}, renderer.name
    assert config['shell_environment_policy']['set'] == {'ANOTHER': 'keep'}, renderer.name

    custom = tomllib.loads(render('''
approval_policy = "never"
sandbox_mode = "read-only"
[sandbox_workspace_write]
network_access = false
[projects."/worktree"]
trust_level = "trusted"
[hooks.state."custom:hook"]
trusted_hash = "abc"
[permissions.project]
extends = "development"
[permissions.development.network.domains]
"internal.example.test" = "allow"
[shell_environment_policy]
set = { GH_CONFIG_DIR = "/var/empty", GH_TOKEN = "custom-fixture", npm_config_userconfig = "/dev/null" }
'''))
    assert custom['approval_policy'] == 'on-request', renderer.name
    assert 'sandbox_mode' not in custom and 'sandbox_workspace_write' not in custom, renderer.name
    assert custom['projects']['/worktree']['trust_level'] == 'trusted', renderer.name
    assert custom['hooks']['state']['custom:hook']['trusted_hash'] == 'abc', renderer.name
    assert custom['permissions']['project']['extends'] == 'development', renderer.name
    assert custom['permissions']['development']['network']['domains']['internal.example.test'] == 'allow', renderer.name
    assert custom['shell_environment_policy']['set'] == {'GH_TOKEN': 'custom-fixture'}, renderer.name

    home = scratch / 'home'
    workspace = home / 'Workspaces'
    worktrees = home / 'worktrees'
    checkout = workspace / 'account [test]' / 'repo'
    untrusted = workspace / 'account [test]' / 'untrusted'
    worktree = worktrees / 'repo' / 'feat' / 'example'
    (checkout / '.git').mkdir(parents=True, exist_ok=True)
    worktree.mkdir(parents=True, exist_ok=True)
    (worktree / '.git').write_text('gitdir: /fixture/worktrees/example\n')
    projects = tomllib.loads(render(f'[projects."{untrusted}"]\ntrust_level = "untrusted"\n'))['projects']
    assert projects[str(untrusted)]['trust_level'] == 'untrusted', renderer.name
    if renderer.name == 'primary':
        for trusted in (workspace, worktrees):
            assert projects[str(trusted)]['trust_level'] == 'trusted', (renderer.name, trusted)
        assert str(checkout) not in projects and str(worktree) not in projects, renderer.name
    else:
        assert set(projects) == {str(untrusted)}, renderer.name

    preserved = tomllib.loads(render('''
model_context_window = 190000
model_auto_compact_token_limit = 150000
[mcp_servers.fetch]
command = "/usr/bin/true"
[mcp_servers.hindsight]
command = "/usr/bin/false"
enabled = false
'''))
    assert preserved['model_context_window'] == 190000, renderer.name
    assert preserved['model_auto_compact_token_limit'] == 150000, renderer.name
    assert preserved['mcp_servers']['fetch']['command'] == '/usr/bin/true', renderer.name
    assert preserved['mcp_servers']['hindsight']['enabled'] is False, renderer.name

    hindsight_server = home / '.hindsight/coding-agents/dist/mcp-server.js'
    hindsight_server.parent.mkdir(parents=True, exist_ok=True)
    hindsight_server.touch()
    with_hindsight = render('')
    assert tomllib.loads(with_hindsight)['mcp_servers']['hindsight']['args'] == [str(hindsight_server)], renderer.name
    assert render(with_hindsight) == with_hindsight, renderer.name

    for delimiter in ("'''", '"""'):
        escaped = r'\"""' + '\n' if delimiter == '"""' else ''
        template = (f'[shell_environment_policy.set]\nCUSTOM = {delimiter}\n{escaped}'
                    '[untouched text]\n\n\n# BEGIN chezmoi Codex permissions\nkeep\n'
                    f'# END chezmoi Codex permissions\n{delimiter}\n'
                    '[features]\n')
        expected = tomllib.loads(template)['shell_environment_policy']['set']
        actual = tomllib.loads(render(template))['shell_environment_policy']['set']
        assert actual == expected, renderer.name

PY

printf 'SUMMARY 2 0\n'
