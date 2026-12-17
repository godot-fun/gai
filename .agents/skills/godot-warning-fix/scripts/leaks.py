"""Audit Godot test scenes for exit leaks using default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/leaks.py --output .godot/leaks test/common/CommonTest.tscn
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from common.dependency_utils import find_repo_root, resolve_tool_bin
from common.output_utils import configure_utf8_stdio


def analyze(text: str, code: int | None) -> dict:
    lines = text.splitlines()
    diagnostic = re.compile(
        r"Leaked instance:|resources? still in use|ObjectDB .*leaked|RID .*leaked|"
        r"leaked .*RID|Orphan Node:|Stray Node:|allocations?.*leaked at exit", re.I
    )
    leaks = [line for line in lines if diagnostic.search(line)]
    errors = [line for line in lines if re.search(r"ERROR:|Parse Error|Assertion failed|FAIL \||\[ERROR\]", line)]
    # A single node can retain several RIDs. Keep the two metrics independent.
    rids = sum(int(n) for n in re.findall(r"(\d+) RID allocations?\b.*leaked", text))
    instances = len(re.findall(r"Leaked instance:", text))
    return dict(exit_code=code, rid_allocations=rids, listed_instances=instances,
                leaks=leaks, errors=errors, ok=code == 0 and not leaks and not errors)


def main() -> int:
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scenes", nargs="+")
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--timeout", type=int, default=120)
    parser.add_argument("--user-arg", action="append", default=[])
    args = parser.parse_args()
    if args.timeout <= 0:
        parser.error("Timeout must be positive")
    project = args.project.resolve()
    if not (project / "project.godot").is_file():
        parser.error("Missing project.godot")
    editor = resolve_tool_bin(find_repo_root(Path(__file__)), "godot")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    results = []
    report = output / "report.json"
    report.write_text("[]", encoding="utf8")
    for i, raw in enumerate(args.scenes, 1):
        path = (project / raw.removeprefix("res://")).resolve(strict=True)
        if not path.is_file() or path.suffix != ".tscn":
            parser.error(f"Expected a test scene: {raw}")
        scene = "res://" + path.relative_to(project).as_posix()
        tag = f"{i:03}-{path.stem}"
        log = output / (tag + ".log")
        capture = output / (tag + ".txt")
        cmd = [editor, "--headless", "--verbose", "--debug", "--ignore-error-breaks", "--path", str(project), "--log-file", str(log), scene]
        if args.user_arg:
            cmd += ["--"] + [a.replace("{log}", str(log)).replace("{id}", tag) for a in args.user_arg]
        with tempfile.TemporaryDirectory() as tmp, capture.open("wb") as stream:
            tmp = str(Path(tmp).resolve())
            env = os.environ.copy()
            if os.name == "nt":
                env.update(APPDATA=tmp, LOCALAPPDATA=tmp)
            else:
                env.update(XDG_DATA_HOME=tmp, XDG_CONFIG_HOME=tmp)
            try:
                code = subprocess.run(cmd, cwd=project, env=env, timeout=args.timeout, stdout=stream, stderr=subprocess.STDOUT).returncode
            except subprocess.TimeoutExpired:
                code = None
        result = analyze(capture.read_text(encoding="utf8", errors="replace"), code)
        results.append(dict(scene=scene, capture=capture.name, **result))
        print(tag, code, "clean" if result["ok"] else "inspect", flush=True)
        report.write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf8")
    flagged = sum(not row["ok"] for row in results)
    print(f"{len(results)} scenes, {flagged} need inspection. Report at {report}")
    return int(flagged > 0)


if __name__ == "__main__":
    sys.exit(main())
