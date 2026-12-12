"""Validate one single-language YAML storyboard in the IndexTTS environment."""
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from storyboard.scripts.validate_storyboard import EMOTIONS, load_storyboard as read_board


def load_storyboard(path: Path) -> dict:
    if path.name not in ("Storyboard_Chinese.yaml", "Storyboard_English.yaml"):
        raise SystemExit("Expected Storyboard_Chinese.yaml or Storyboard_English.yaml")
    try:
        return read_board(path)
    except ValueError as exc:
        raise SystemExit(str(exc)) from exc


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("storyboard", type=Path)
    data = load_storyboard(parser.parse_args().storyboard)
    print(f"{data['language']}: {len(data['shots'])} shots")
