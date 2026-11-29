# audio-trim

unit tests:

```bash
.dependency/python/python .agents/skills/audio-trim/scripts/test_trim.py
```

Manual CLI (default output: `<audio-dir>/audio-trim/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-trim/scripts/trim.py --audio .agents/skills/fixtures/audio/han.wav
```

Custom threshold:

```bash
.dependency/python/python .agents/skills/audio-trim/scripts/trim.py --audio .agents/skills/fixtures/audio/han.wav -t -45
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-trim/scripts/trim.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/trim
```
