import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from uuid import uuid4

import importlib.util

source = (Path(__file__).resolve().parents[1] / "private_dot_local/private_share"
          / "private_hermes-secretary/private_tasks/private_progress.py")
spec = importlib.util.spec_from_file_location("progress", source)
progress = importlib.util.module_from_spec(spec)
spec.loader.exec_module(progress)


class Progress(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "tasks"
        self.root.mkdir()
        self.tree = str((Path(temp.name) / "tree").resolve())
        self.link = "https://github.com/example/sample/issues/7"
        self.scope_file = self.root / "rex-scope.json"
        self.scope_file.write_text(json.dumps({"sessions": [{"session": "fixture", "repositories":
                                    ["example/sample", "example/front"]}]}))

    def test_same_issue_two_workstreams_and_versioned_answer(self):
        def start(role):
            return progress.start(self.root, "sample", self.link, self.tree + role, role, "Tests passed", sample=True)
        api, front = start("API"), start("front")
        def update(rev, state, text):
            return progress.update(self.root, front["work_id"], rev, state, text, sample=True)
        question = update(1, "waiting", "Which label?")
        saved = update(2, "recorded", "Tests are ready")
        self.assertEqual((saved["state"], saved["question"]), ("waiting", "Which label?"))
        self.assertEqual(saved["question_evidence"], question["evidence"])
        self.assertEqual(saved["question_evidence_at"], question["evidence_at"])
        with self.assertRaises(ValueError):
            update(2, "answered", "Stale")
        update(3, "answered", "Retry")
        update(4, "waiting", "Which color?")
        with self.assertRaises(ValueError):
            update(3, "answered", "stale even though waiting again")
        rows = progress.records(self.root, ["sample"], sample=True)
        self.assertEqual({r["work_id"]: r["worktree"] for r in rows},
                         {api["work_id"]: self.tree+"API", front["work_id"]: self.tree+"front"})
        self.assertEqual([r["question"] for r in rows if "question" in r], ["Which color?"])
        self.assertEqual(progress.records(self.root, ["sample"], True, self.link+"1"), [])
        self.assertEqual(progress.records(self.root, ["fixture"], True), [])
        self.assertFalse(progress.database(self.root, False).exists())

    def test_contract_and_registry(self):
        with patch.object(progress, "account", return_value="A"), patch.object(progress, "checkout", return_value=("example/front", "B")):
            with self.assertRaises(ValueError):
                progress.start(self.root, "fixture", self.link, self.tree, "front", "Done")
        with patch.object(progress, "account", return_value="A"), patch.object(progress, "checkout", return_value=("example/front", "A")):
            r = progress.start(self.root, "fixture", self.link, self.tree, "front", "Done")
        with patch.object(progress, "account", return_value="B"):
            self.assertEqual(progress.records(self.root, ["fixture"]), [])
            with self.assertRaises(ValueError):
                progress.update(self.root, r["work_id"], 1, "complete", "Good")
        self.scope_file.write_text('{"sessions":[{"session":"fixture","repositories":["example/sample"]}]}')
        with patch.object(progress, "account", return_value="A"):
            self.assertEqual(progress.records(self.root, ["fixture"]), [])

    def test_malformed_scope_is_reported(self):
        for data in ([], {"sessions": None}, {"sessions": [{"session": "fixture", "repositories": None}]}):
            self.scope_file.write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                progress.scope(self.root, False)

    def test_rex_closed_pane_and_question_versions(self):
        ident = str(uuid4())
        d = self.root.parent / "rex/requests" / ident
        d.mkdir(parents=True)
        (d/"draft.json").write_text(json.dumps({"request_id": ident, "issue_url": self.link,
                                             "body_hash": "fixture", "progress_scope": {"account":"A", "repository":"example/front",
                                        "worktree":self.tree, "project":"fixture"}, "target": {"cwd": self.tree}, "route": {"project": "fixture", "role": "front"}}))
        def reply(name, body):
            data = f"{ident}\n{body}\n".encode()
            (d/(name+".txt")).write_bytes(data)
            return f"{hashlib.sha256(data).hexdigest()}:{(d/(name+'.txt')).stat().st_mtime_ns}"
        def read():
            return progress.records(self.root, ["fixture"])
        with patch.object(progress, "account", return_value="A"), patch.object(progress, "checkout", return_value=("example/front", "A")):
            reply("progress", "Tests passed")
            self.assertEqual(read(), [])
            (d/"attempt.json").write_text(json.dumps({"request_id":ident, "body_hash":"fixture"}))
            v1 = reply("question", "1. Which label?")
            pinned = (d/"draft.json").read_text()
            draft = json.loads(pinned)
            del draft["progress_scope"]
            (d/"draft.json").write_text(json.dumps(draft))
            self.assertEqual(read(), [])
            (d/"draft.json").write_text(pinned)
            self.assertEqual(read()[0]["last_progress"]["summary"], "Tests passed")
            reply("answer", "wrong hash\nStale reply")
            self.assertEqual(read()[0]["state"], "waiting")
            progress.answer_rex(self.root, "fixture", ident, v1, "Use Retry")
            self.assertEqual(read()[0]["state"], "answered")
            # Even a replacement question with identical text has its own version.
            v2 = reply("question", "1. Which label?")
            self.assertNotEqual(v1, v2)
            reply("answer", v1+"\nLate reply to first question")
            self.assertEqual(read()[0]["state"], "waiting")
            self.assertEqual(read()[0]["question_version"], v2)
            reply("answer", v2+"\nBlack")
            received = read()[0]
            self.assertEqual((received["state"],received["summary"]), ("answered","Black"))
            reply("result", "Reviewed")
            self.assertEqual(read()[0]["state"], "complete")
            self.assertEqual(progress.records(self.root, ["sample"], True), [])
            with patch.object(progress, "checkout", side_effect=AssertionError("do not look at replacement checkout")):
                self.assertEqual(read()[0]["worktree"], self.tree)
            self.scope_file.write_text('{"sessions":[{"session":"fixture","repositories":["example/sample"]}]}')
            self.assertEqual(read(), [])


    def test_clean_home_install_and_reapply(self):
        base = self.root.parent
        home = base / "home"
        tasks = home / ".local/share/hermes-secretary/tasks"
        helpers = home / ".local/share/agent-config"
        skill = home / ".agents/skills/issue-development"
        for target in (tasks, helpers, skill):
            target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        config = home / ".config/chezmoi"
        config.mkdir(parents=True)
        chezmoi_config = config / "chezmoi.toml"
        chezmoi_config.touch()
        checkout = Path(__file__).resolve().parents[1]
        env = {"HOME": str(home), "PATH": os.environ["PATH"], "XDG_CONFIG_HOME": str(home / ".config"),
               "CODEX_HOME": str(home / ".config/codex"), "GIT_CONFIG_NOSYSTEM": "1"}
        def run(*args):
            return subprocess.check_output(args, cwd=base, env=env, text=True)
        def apply():
            run("chezmoi", "--source", checkout, "--destination", home, "--config", chezmoi_config,
                "apply", "--exclude=scripts", tasks, helpers, skill)
        apply()
        self.assertEqual(json.loads((tasks / "rex-scope.json").read_text()), {"sessions": []})
        self.assertTrue((skill / "SKILL.md").is_file())
        (config / "agent-config.json").write_bytes((helpers / "agent-config.sample.json").read_bytes())
        registry = {"sessions": [{"session": "demo", "repositories": ["example/api"]}]}
        (tasks / "rex-scope.json").write_text(json.dumps(registry))
        repo = base / "api"
        run("git", "init", "-q", repo)
        run("git", "-C", repo, "remote", "add", "origin", "https://github.com/example/api.git")
        run("git", "-C", repo, "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "-q", "--allow-empty", "-m", "seed")
        cli = [sys.executable, tasks / "progress.py"]
        issue = "https://github.com/example/api/issues/3"
        started = json.loads(run(*cli, "start", "--project", "demo", "--source", issue,
                                 "--worktree", repo, "--role", "api", "--summary", "ready"))
        run(*cli, "update", "--work-id", started["work_id"], "--revision", "1",
            "--state", "waiting", "--summary", "Which label?")
        apply()
        self.assertEqual(json.loads((tasks / "rex-scope.json").read_text()), registry)
        rows = json.loads(run(*cli, "list", "--project", "demo", "--source", issue))
        self.assertEqual([(r["work_id"], r["revision"], r["question"]) for r in rows],
                         [(started["work_id"], 2, "Which label?")])


if __name__ == "__main__":
    unittest.main()
