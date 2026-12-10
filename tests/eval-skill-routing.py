"""Opt-in GPT-6.2 routing probe. Run with python3 tests/eval-skill-routing.py [REV].

Use the working tree by default, or a local Git revision as a baseline. Sends only
skill descriptions, the common routing section, one router instruction and synthetic
requests. No tools, extensions, MCP servers, project context or persisted session.
"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CASES = [
    ('3つのREADMEで同じ誤字を直して。手順は決まっています。', 'direct'),
    ('単一ファイルの変更後にだけ起きる性能劣化について原因を調べたい。', 'poteto-mode'),
    ('GitHub Issue のチケット番号とは何ですか？ 一般的な意味だけ教えて。', 'direct'),
    ('Linear で今期の未完了チケットを一覧にして。', 'linear'),
    ('この状態機械の考え方を教えて。題材は自販機です。', 'direct'),
    ('Rive CLI で既存のアートボードを調べたい。', 'rive'),
    ('この brew install コマンドの意味を説明して。導入はしません。', 'direct'),
    ('採用が決まった CLI をこの dotfiles に追加して。', 'tool-adopt'),
]


def source(path):
    if len(sys.argv) == 1:
        return (ROOT / path).read_text()
    return subprocess.check_output(['git', 'show', f'{sys.argv[1]}:{path}'], cwd=ROOT, text=True)


def main():
    router = source('.chezmoitemplates/codex-request-router.toml')
    policy = next(line for line in router.splitlines() if 'pstack:poteto-mode' in line)
    common = source('.chezmoitemplates/agent-instructions/common.md').split('## Skill Routing\n')[1].split('\n## ')[0]
    catalog = [source(f'private_dot_config/claude/skills/{skill}/SKILL.md').split('---')[1].strip()
               for skill in ('linear', 'rive', 'tool-adopt', 'gemini')]
    prompt = '\n'.join([common, policy, *catalog, 'Classify each independent request. Choose the first route from direct, poteto-mode, linear, rive, tool-adopt, gemini. Return only a JSON array of route names in input order. Do not carry out the requests.', json.dumps([q for q, _ in CASES], ensure_ascii=False)])
    with tempfile.TemporaryDirectory() as cwd:
        result = subprocess.run(['pi', '--model', 'openai-codex/gpt-6.2-sol', '--thinking', 'low',
                                 '--no-session', '--no-context-files', '--no-extensions', '--no-tools',
                                 '--no-mcp', '--no-skills', '--no-prompt-templates', '-p', prompt],
                                cwd=cwd, check=True, capture_output=True, text=True, timeout=120)
    routes = json.loads(result.stdout.strip())
    for (question, expected), actual in zip(CASES, routes, strict=True):
        print(f'{actual} (expected {expected}): {question}')
    return routes != [expected for _, expected in CASES]


if __name__ == '__main__':
    sys.exit(main())
