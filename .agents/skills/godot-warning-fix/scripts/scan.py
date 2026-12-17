"""Collect structured GDScript load warnings using the manifest Godot editor.

Use default python from .dependency/manifest.json, never host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --output .godot/warnings-before.json
    .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --check --output .godot/warnings-after.json
"""

import argparse
import csv
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from common.dependency_utils import find_repo_root, resolve_tool_bin
from common.output_utils import configure_utf8_stdio


def discover(project: Path, paths: list[str]) -> list[str]:
    if not (project / "project.godot").is_file():
        raise ValueError(f"Missing project.godot in {project}")
    scripts = set()
    for raw in paths or ["."]:
        path = (project / raw.removeprefix("res://")).resolve(strict=True)
        path.relative_to(project)
        if path.is_file() and path.suffix == ".gd":
            scripts.add(path)
        elif path.is_dir():
            scripts.update(walk_scripts(path))
        else:
            raise ValueError(f"Expected a .gd file or directory: {raw}")
    if not scripts:
        raise ValueError("No GDScript files found")
    return sorted("res://" + path.relative_to(project).as_posix() for path in scripts)


def walk_scripts(folder: Path):
    if (folder / ".gdignore").exists():
        return
    for item in folder.iterdir():
        if item.name.startswith(".") or item.is_symlink() or item.is_junction():
            continue
        if item.is_dir():
            if not (item / "project.godot").exists():
                yield from walk_scripts(item)
        elif item.suffix == ".gd":
            yield item


def scan(project: Path, scripts: list[str], log_file: Path | None) -> list[dict]:
    # The scanner owns the toolchain. The target only needs a Godot project.
    tool_root = find_repo_root(Path(__file__))
    if tool_root is None:
        raise ValueError("Missing .dependency/manifest.json in the skill installation")
    try:
        editor = resolve_tool_bin(tool_root, "godot")
    except SystemExit as error:
        raise ValueError("Godot is unavailable in the dependency manifest") from error
    runner = Path(__file__).resolve().with_suffix(".gd")
    with tempfile.TemporaryDirectory(prefix="godot-warnings-") as temp:
        inputs = Path(temp) / "files.txt"
        report = Path(temp) / "report.json"
        log = Path(temp) / "engine.log"
        inputs.write_text("\n".join(scripts), encoding="utf-8", newline="\n")
        command = [
            editor, "--headless", "--debug", "--ignore-error-breaks", "--path", project,
            "--log-file", log, "--script", runner, "--", inputs, report, "--log-file", log,
        ]
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
        output = result.stdout.decode("utf-8", errors="replace").replace("\r", "")
        if log_file:
            log_file.parent.mkdir(parents=True, exist_ok=True)
            log_file.write_text(output, encoding="utf-8")
        # Godot may return zero after a parse or runtime error. The app also
        # echoes warnings as "[ERROR] - Caused by", so match engine prefixes.
        if result.returncode or not report.exists() or re.search(r"^(?:SCRIPT |SHADER )?ERROR:", output, re.M):
            raise ValueError(f"Godot scan failed (exit {result.returncode})\n{output}")
        data = json.loads(report.read_text(encoding="utf-8"))
        if data["errors"]:
            raise ValueError(f"Godot reported errors: {data['errors']}")
        if data["loaded"] != len(scripts):
            raise ValueError(f"Loaded {data['loaded']} of {len(scripts)} scripts")
        requested = set(scripts)
        unique = {}
        for row in data["warnings"]:
            if row["file"] in requested:
                unique[row["file"], row["line"], row["code"], row["message"]] = row
        return [unique[key] for key in sorted(unique)]


def write_report(path: Path, loaded: int, warnings: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == ".csv":
        with path.open("w", encoding="utf-8-sig", newline="") as stream:
            writer = csv.DictWriter(stream, fieldnames=["file", "line", "code", "message"])
            writer.writeheader()
            writer.writerows(warnings)
    else:
        data = {"loaded": loaded, "warnings": warnings}
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("paths", nargs="*", help="Project-relative .gd files or directories")
    parser.add_argument("--project", type=Path, default=Path.cwd(), help="Godot project root")
    parser.add_argument("--output", "-o", type=Path, help="Write a .json or .csv report")
    parser.add_argument("--log-file", type=Path, help="Keep the full Godot console output in a .log file")
    parser.add_argument("--check", action="store_true", help="Exit 1 if warnings remain")
    args = parser.parse_args()
    if args.output and args.output.suffix not in (".json", ".csv"):
        parser.error("--output must end in .json or .csv")
    if args.log_file and args.log_file.suffix != ".log":
        parser.error("--log-file must end in .log")
    try:
        project = args.project.resolve()
        scripts = discover(project, args.paths)
        warnings = scan(project, scripts, args.log_file)
        if args.output:
            write_report(args.output, len(scripts), warnings)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        print(error, file=sys.stderr)
        return 2
    for row in warnings:
        print(f"{row['file']}:{row['line']} [{row['code']}] {row['message']}")
    print(f"Loaded {len(scripts)} scripts, {len(warnings)} GDScript warnings")
    return 1 if args.check and warnings else 0


if __name__ == "__main__":
    sys.exit(main())
