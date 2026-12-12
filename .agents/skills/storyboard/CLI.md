# storyboard

Run from the repository root with the default Python. If PyYAML is missing:

```bash
.dependency/python/python -m pip install PyYAML==6.0.3
```

Unit tests:

```bash
.dependency/python/python .agents/skills/storyboard/scripts/test_validate_storyboard.py
```

Manual CLI (one generated storyboard):

```bash
.dependency/python/python .agents/skills/storyboard/scripts/validate_storyboard.py output/Storyboard_Chinese.yaml
```

Cross-language validation (list every expected file to catch missing translations):

```bash
.dependency/python/python .agents/skills/storyboard/scripts/validate_storyboard.py output/Storyboard_Chinese.yaml output/Storyboard_English.yaml
```
