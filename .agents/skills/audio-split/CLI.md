# audio-split

unit tests:

```bash
.dependency/python/python .agents/skills/audio-split/scripts/test_split.py
```

Manual CLI (default output: `<audio-dir>/audio-split/<basename>_part1.ext` and `<basename>_part2.ext`):

```bash
.dependency/python/python .agents/skills/audio-split/scripts/split.py --audio .agents/skills/fixtures/audio/han.wav
```

Split at a specific time (seconds):

```bash
.dependency/python/python .agents/skills/audio-split/scripts/split.py --audio .agents/skills/fixtures/audio/han.wav -s 1.25
```

Custom output directory:

```bash
.dependency/python/python .agents/skills/audio-split/scripts/split.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/split
```
