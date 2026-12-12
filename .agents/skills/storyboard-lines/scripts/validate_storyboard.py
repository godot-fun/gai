"""
Validate one or more Storyboard_<Language>.yaml files after generation.

Run from the repository root with the default Python and PyYAML.

Usage
-----
    .dependency/python/python .agents/skills/storyboard-lines/scripts/validate_storyboard.py output/Storyboard_Chinese.yaml
    .dependency/python/python .agents/skills/storyboard-lines/scripts/validate_storyboard.py output/Storyboard_Chinese.yaml output/Storyboard_English.yaml
    .dependency/python/python .agents/skills/storyboard-lines/scripts/validate_storyboard.py --help

Checks
------
List every expected file explicitly so missing translations are reported.
Each file must contain a nonempty YAML list with consecutive integer IDs from 1,
an IndexTTS2 emotion, nonempty text and an optional weight from 0 to 1 (default 0.6).
Languages must be unique and agree on shot count, IDs, emotions and weights.
This read-only check does not assess translation accuracy or generate speech.

Exit codes
----------
    0  Validation passed or help displayed.
    1  File or validation error. See stderr for details.
    2  Invalid command-line arguments.
"""

import argparse
import re
import sys
from pathlib import Path

import yaml


# IndexTTS2 uses each list index as the corresponding emotion vector position.
EMOTIONS: list[str] = [
    "happy",
    "angry",
    "sad",
    "afraid",
    "disgusted",
    "melancholic",
    "surprised",
    "calm",
]


def load_storyboard(path: Path) -> dict:
    if not re.fullmatch(r"Storyboard_[A-Z][a-z]+(?:[ -][A-Z][a-z]+)*\.yaml", path.name):
        raise ValueError(f"{path}: expected Storyboard_<Language>.yaml")
    language = path.stem.removeprefix("Storyboard_")
    try:
        source = path.read_text(encoding="utf-8-sig")
        # Inspect each mapping before PyYAML collapses duplicate keys.
        loader = yaml.SafeLoader(source)
        try:
            node = loader.get_single_node()
            if isinstance(node, yaml.SequenceNode):
                for index, item in enumerate(node.value, 1):
                    if isinstance(item, yaml.MappingNode):
                        keys = [key.value for key, _ in item.value if isinstance(key, yaml.ScalarNode)]
                        if len(keys) != len(set(keys)):
                            raise ValueError(f"{path}, shot {index}: duplicate storyboard field")
            rows = loader.construct_document(node) if node else None
        finally:
            loader.dispose()
    except (OSError, UnicodeError, yaml.YAMLError) as exc:
        raise ValueError(f"{path}: {exc}") from exc
    if not isinstance(rows, list) or not rows:
        raise ValueError(f"{path}: expected a non-empty list of shots")

    shots = []
    for index, row in enumerate(rows, 1):
        where = f"{path}, shot {index}"
        if not isinstance(row, dict) or row.keys() - {"id", "emotion", "weight", "text"}:
            raise ValueError(f"{where}: expected id, emotion, optional weight and text")
        if type(row.get("id")) is not int or row["id"] != index:
            raise ValueError(f"{where}: expected consecutive integer id {index}")
        emotion = row.get("emotion")
        if not isinstance(emotion, str) or emotion not in EMOTIONS:
            raise ValueError(f"{where}: invalid emotion {emotion!r}, expected one of {', '.join(EMOTIONS)}")
        weight = row.get("weight", 0.6)
        if type(weight) not in (float, int) or not 0 <= weight <= 1:
            raise ValueError(f"{where}: weight must be a number in [0, 1]")
        text = row.get("text")
        if not isinstance(text, str) or not text.strip():
            raise ValueError(f"{where}: expected non-empty text, quote it or use a block scalar")
        shots.append({"id": f"{index:02d}", "emotion": emotion, "weight": weight, "text": text.strip()})
    return {"language": language, "shots": shots}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("files", nargs="+", type=Path, help="All expected Storyboard_<Language>.yaml paths")
    paths = parser.parse_args(argv).files
    errors = []
    languages = set()
    reference = None
    for path in paths:
        try:
            board = load_storyboard(path)
        except ValueError as exc:
            errors.append(str(exc))
            continue
        language = board["language"]
        if language in languages:
            errors.append(f"{path}: duplicate language {language}")
            continue
        languages.add(language)
        shots = board["shots"]
        if reference is None:
            reference = shots
            source = path
            continue
        if len(shots) != len(reference):
            errors.append(f"{path}: {len(shots)} shots, expected {len(reference)} from {source}")
        # The shared reader already enforces consecutive IDs from 1.
        for shot, expected in zip(shots, reference):
            for field in ("emotion", "weight"):
                if shot[field] != expected[field]:
                    errors.append(
                        f"{path}, shot {shot['id']}: {field}={shot[field]!r}, "
                        f"expected {expected[field]!r} from {source}"
                    )
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"PASS: {len(paths)} files, {len(reference)} shots each ({', '.join(sorted(languages))})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
