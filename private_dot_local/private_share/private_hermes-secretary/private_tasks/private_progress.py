"""Record one accountable workstream per Issue/worktree and read its latest evidence."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import stat
import subprocess
from uuid import UUID, uuid4

ROOT = Path.home() / ".local/share/hermes-secretary/tasks"
ISSUE = re.compile(r"https://github\.com/([a-zA-Z0-9-]+/[a-zA-Z0-9_.-]+)/issues/[1-9][0-9]*")
ORIGIN = re.compile(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?", re.I)


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def short(text, size=420):
    if not isinstance(text, str) or not text.strip() or len(text) > size or not text.isprintable():
        raise ValueError(f"空でない1行（{size}文字以内）が必要です")
    return text.strip()


def uuid(text):
    if str(UUID(text)) != text:
        raise ValueError("正規のUUIDが必要です")
    return text


def scope(root, sample):
    if sample:
        return {"sample": {"example/sample"}}
    registry = json.loads((root / "rex-scope.json").read_text())
    sessions = registry.get("sessions") if isinstance(registry, dict) else None
    if not isinstance(sessions, list):
        raise ValueError("案件登録の形式が無効です")
    allowed = {}
    for row in sessions:
        if (not isinstance(row, dict) or not isinstance(row.get("session"), str)
                or not isinstance(row.get("repositories"), list)
                or not all(isinstance(r, str) for r in row["repositories"])
                or row["session"] in allowed):
            raise ValueError("案件登録の形式が無効です")
        allowed[row["session"]] = {r.casefold() for r in row["repositories"]}
    return allowed


def repo(source):
    match = ISSUE.fullmatch(source or "")
    if not match:
        raise ValueError("GitHub Issue URLが必要です")
    return match[1].casefold()


def account(sample):
    if sample:
        return "sample"
    home = os.getenv("CODEX_HOME")
    base = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    if home and Path(home) in (base / "codex", base / "codex_pxgrid"):
        return str(Path(home))
    raise ValueError("現在のCodex契約を照合できません")


def checkout(worktree):
    def git(*args):
        return subprocess.run(["/usr/bin/git", "-C", worktree, *args], capture_output=True,
                              check=True, timeout=4, text=True).stdout.strip()
    top = git("rev-parse", "--show-toplevel")
    origin = ORIGIN.fullmatch(git("config", "--get", "remote.origin.url"))
    if Path(top).resolve() != Path(worktree).resolve() or not origin:
        raise ValueError("GitHub originのあるworktreeルートが必要です")
    # Linked worktrees can live outside the normal contract-specific directory.
    primary = git("worktree", "list", "--porcelain").splitlines()[0].removeprefix("worktree ")
    env = dict(os.environ)
    env.pop("AGENT_ENV", None)
    result = subprocess.run(["node", str(Path.home() / ".local/share/agent-config/launch-env.js"),
                             "--family", "codex"], cwd=primary, env=env, capture_output=True,
                            check=True, timeout=5, text=True)
    homes = [line.removeprefix("env CODEX_HOME ") for line in result.stdout.splitlines()
             if line.startswith("env CODEX_HOME ")]
    if len(homes) != 1:
        raise ValueError("worktreeの契約を特定できません")
    return origin[1].casefold(), homes[0]


def database(root, sample):
    return root / ("sample-progress.sqlite3" if sample else "progress.sqlite3")


def writer(root, sample):
    path = database(root, sample)
    fd = os.open(path, os.O_CREAT | os.O_NOFOLLOW | os.O_RDWR, 0o600)
    os.close(fd)
    conn = sqlite3.connect(path, timeout=8)
    conn.execute("CREATE TABLE IF NOT EXISTS work (id TEXT PRIMARY KEY, account TEXT, project TEXT, source TEXT, data TEXT)")
    conn.execute("CREATE TABLE IF NOT EXISTS answers (id TEXT, version TEXT, account TEXT, data TEXT, PRIMARY KEY(id,version,account))")
    return conn


def reader(root, sample):
    path = database(root, sample)
    if path.is_symlink():
        raise ValueError("進捗DBへのリンクを読み取れません")
    return sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)


def start(root, project, source, worktree, role, summary, work_id=None, sample=False):
    ident, owner = uuid(work_id) if work_id else str(uuid4()), account(sample)
    allowed = scope(root, sample).get(project, set())
    if repo(source) not in allowed or not Path(worktree).is_absolute():
        raise ValueError("Issueまたはworktreeが案件の対象外です")
    tree = str(Path(worktree).resolve())
    origin = repo(source)
    if not sample:
        origin, contract = checkout(tree)
        if origin not in allowed or owner != contract:
            raise ValueError("worktreeの契約またはリポジトリが案件と一致しません")
    row = dict(work_id=ident, project=project, source=source, repository=origin, worktree=tree, role=short(role, 80),
               summary=short(summary), state="recorded", revision=1, evidence_at=now(),
               evidence=f"progress:{ident}@1")
    with closing(writer(root, sample)) as conn, conn:
        conn.execute("INSERT INTO work VALUES(?,?,?,?,?)", (ident, owner, project, source, json.dumps(row)))
    return row


def update(root, ident, revision, state, summary, sample=False):
    owner, summary = account(sample), short(summary)
    allowed = scope(root, sample)
    if state not in ("recorded", "waiting", "answered", "complete"):
        raise ValueError("不明な進捗状態")
    with closing(writer(root, sample)) as conn, conn:
        conn.execute("BEGIN IMMEDIATE")
        item = conn.execute("SELECT data FROM work WHERE id=? AND account=?", (uuid(ident), owner)).fetchone()
        if not item:
            raise ValueError("この契約で参照できる作業IDがありません")
        row = json.loads(item[0])
        if not {repo(row["source"]), row["repository"]} <= allowed.get(row["project"], set()):
            raise ValueError("作業の案件登録を確認してください")
        if row["revision"] != revision:
            raise ValueError("進捗の版が変わりました。最新の記録を確認してください")
        if row["state"] == "complete" or (state == "answered" and row["state"] != "waiting"):
            raise ValueError("現在の状態ではその更新はできません")
        if row["state"] == "recorded" and state == "waiting":
            row["last_progress"] = {k: row[k] for k in ("summary", "evidence", "evidence_at")}
        if state in ("recorded", "complete") and not row.get("question"):
            row.pop("last_progress", None)
        if state == "waiting":
            row["question"] = summary
        elif state in ("answered", "complete"):
            for key in ("question", "question_evidence_at", "question_evidence"):
                row.pop(key, None)
        row.update(state="waiting" if row.get("question") else state, summary=summary,
                   revision=revision + 1, evidence_at=now(), evidence=f"progress:{ident}@{revision + 1}")
        if state == "waiting":
            row.update(question_evidence_at=row["evidence_at"], question_evidence=row["evidence"])
        if state == "recorded" and row.get("question"):
            row["last_progress"] = {k: row[k] for k in ("summary", "evidence", "evidence_at")}
        conn.execute("UPDATE work SET data=? WHERE id=?", (json.dumps(row), ident))
    return row


def read_file(path, limit):
    try:
        fd = os.open(path, os.O_NOFOLLOW | os.O_NONBLOCK | os.O_RDONLY)
    except FileNotFoundError:
        return None
    with os.fdopen(fd, "rb") as handle:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit:
            raise ValueError("依頼記録の形式またはサイズを確認してください")
        data = handle.read(limit + 1)
        if len(data) != info.st_size or os.fstat(fd).st_mtime_ns != info.st_mtime_ns:
            raise ValueError("依頼記録は更新中です")
        return data, datetime.fromtimestamp(info.st_mtime, timezone.utc).isoformat(), info.st_mtime_ns


def rex_rows(root, allowed, selected, owner, source):
    requests = root.parent / "rex/requests"
    if requests.is_symlink() or requests.parent.is_symlink():
        raise ValueError("依頼ディレクトリの場所を確認してください")
    if not requests.is_dir():
        return
    for directory in requests.iterdir():
        if directory.is_symlink() or not directory.is_dir():
            continue
        try:
            ident = uuid(directory.name)
        except ValueError:
            continue
        raw = read_file(directory / "draft.json", 32768)
        if not raw:
            continue
        draft = json.loads(raw[0])
        if not isinstance(draft, dict):
            raise ValueError("Rex依頼記録の形式が無効です")
        link = draft.get("issue_url")
        if not isinstance(link, str) or not ISSUE.fullmatch(link) or (source and link != source):
            continue
        pin = draft.get("progress_scope")
        if not isinstance(pin, dict):
            continue  # Legacy requests cannot prove the original contract after a pane closes.
        project, tree = pin.get("project"), pin.get("worktree")
        if not isinstance(project, str) or project not in selected or pin.get("account") != owner:
            continue
        target = draft.get("target")
        origin = pin.get("repository")
        if (draft.get("request_id") != ident or not isinstance(target, dict)
                or not isinstance(tree, str) or not Path(tree).is_absolute()
                or not isinstance(origin, str) or not {origin.casefold(), repo(link)} <= allowed[project]):
            continue
        route = draft.get("route") or {}
        if not isinstance(route, dict):
            raise ValueError("Rex案件宛先の形式が無効です")
        if route.get("project") and (
                not isinstance(route["project"], str) or route["project"].casefold() != project.casefold()
                or sum(p.casefold() == project.casefold() for p in allowed) != 1):
            continue
        attempt = read_file(directory / "attempt.json", 32768)
        if not attempt:
            continue
        marker = json.loads(attempt[0])
        if (not isinstance(marker, dict) or marker.get("request_id") != ident or not draft.get("body_hash")
                or marker.get("body_hash") != draft.get("body_hash")):
            continue
        replies = {}
        for name in ("receipt", "progress", "question", "result"):
            reply = read_file(directory / (name + ".txt"), 16384)
            if not reply:
                continue
            first, _, body = reply[0].partition(b"\n")
            if first.rstrip(b"\r") != ident.encode():
                continue
            message = " ".join(body.decode().split())[:420]
            if name == "receipt" or message:
                replies[name] = (message or "依頼ID付きの受領記録", reply[1], f"{hashlib.sha256(reply[0]).hexdigest()}:{reply[2]}")
        name = next((n for n in ("result", "question", "progress", "receipt") if n in replies), None)
        if not name:
            continue
        summary, at, version = replies[name]
        row = dict(project=project, source=link, work_id=ident, worktree=tree, summary=summary,
                   state={"result": "complete", "question": "waiting"}.get(name, "recorded"),
                   role=route.get("role"), evidence_at=at, evidence=f"rex:{ident}/{name}.txt")
        if name == "question":
            row.update(question=summary, question_version=version, question_evidence_at=at, question_evidence=row["evidence"])
            if "progress" in replies:
                row["last_progress"] = {"summary": replies["progress"][0], "evidence_at": replies["progress"][1],
                                        "evidence": f"rex:{ident}/progress.txt"}
            answer = read_file(directory / "answer.txt", 16384)
            if answer:
                fields = answer[0].decode().splitlines()
                if len(fields) >= 3 and fields[:2] == [ident, version] and " ".join(fields[2:]).strip():
                    for key in ("question", "question_evidence", "question_evidence_at"):
                        row.pop(key)
                    row.update(state="answered", summary=" ".join(" ".join(fields[2:]).split())[:420],
                               evidence=f"rex:{ident}/answer.txt", evidence_at=answer[1])
        yield row


def records(root, projects, sample=False, source=None):
    """Read only the requested projects, Issue and current account's checkpoints."""
    selected = set(projects)
    if source is not None:
        repo(source)
    if not selected:
        return []
    db_exists = database(root, sample).exists()
    if not db_exists and (sample or not (root.parent / "rex/requests").is_dir()):
        return []
    allowed = scope(root, sample)
    selected.intersection_update(allowed)
    if not selected:
        return []
    owner = account(sample)
    rows = [] if sample else list(rex_rows(root, allowed, selected, owner, source))
    if db_exists:
        with closing(reader(root, sample)) as conn:
            for project in sorted(selected):
                query = "SELECT data FROM work WHERE project=? AND account=?"
                params = (project, owner)
                if source:
                    query += " AND source=?"
                    params += (source,)
                for (data,) in conn.execute(query, params):
                    row = json.loads(data)
                    if {repo(row["source"]), row["repository"]} <= allowed[project]:
                        rows.append(row)
            for row in rows:
                if row.get("question_version") and row["state"] == "waiting":
                    answer = conn.execute("SELECT data FROM answers WHERE id=? AND version=? AND account=?",
                                          (row["work_id"], row["question_version"], owner)).fetchone()
                    if answer:
                        for key in ("question", "question_evidence", "question_evidence_at"):
                            row.pop(key)
                        row.update(json.loads(answer[0]))
    return sorted(rows, key=lambda r: (r["project"], r["source"], r["work_id"]))


def answer_rex(root, project, ident, version, summary):
    ident, owner, summary = uuid(ident), account(False), short(summary)
    current = next((r for r in records(root, [project]) if r["work_id"] == ident
                    and r["state"] == "waiting" and r.get("question_version") == version), None)
    if not current:
        raise ValueError("未解決の質問とその版を照合できません")
    change = dict(state="answered", summary=summary, evidence=f"progress:{ident}/answer/{version}",
                  evidence_at=now())
    with closing(writer(root, False)) as conn, conn:
        conn.execute("INSERT INTO answers VALUES(?,?,?,?)", (ident, version, owner, json.dumps(change)))
    # Version-keyed answer is ignored if the request changes its question concurrently.
    return change


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(os.getenv("HERMES_TASKS_DIR", ROOT)))
    parser.add_argument("--sample", action="store_true")
    commands = parser.add_subparsers(dest="command", required=True)
    new = commands.add_parser("start")
    for field in ("project", "source", "worktree", "role", "summary"):
        new.add_argument("--" + field, required=True)
    new.add_argument("--work-id")
    edit = commands.add_parser("update")
    edit.add_argument("--work-id", required=True)
    edit.add_argument("--revision", type=int, required=True)
    edit.add_argument("--state", choices=["recorded", "waiting", "answered", "complete"], required=True)
    edit.add_argument("--summary", required=True)
    ask = commands.add_parser("answer-rex")
    for field in ("project", "work-id", "question-version", "summary"):
        ask.add_argument("--" + field, required=True)
    show = commands.add_parser("list")
    show.add_argument("--project", required=True)
    show.add_argument("--source")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    try:
        if args.command == "start":
            result = start(root, args.project, args.source, args.worktree, args.role, args.summary,
                           args.work_id, args.sample)
        elif args.command == "update":
            result = update(root, args.work_id, args.revision, args.state, args.summary, args.sample)
        elif args.command == "answer-rex":
            if args.sample:
                raise ValueError("合成環境からRexの実依頼へ回答できません")
            result = answer_rex(root, args.project, args.work_id, args.question_version, args.summary)
        else:
            result = records(root, [args.project], args.sample, args.source)
        print(json.dumps(result, ensure_ascii=False))
    except (KeyError, ValueError, OSError, subprocess.SubprocessError, sqlite3.Error) as error:
        parser.exit(1, f"進捗未取得または未記録: {error}\n")


if __name__ == "__main__":
    main()
