# audio-loudness-normalization

unit tests:

```bash
.dependency/python/python .agents/skills/audio-loudness-normalization/scripts/test_normalize.py
```

Manual CLI (default output: `<audio-dir>/audio-loudness-normalization/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-loudness-normalization/scripts/normalize.py --audio .agents/skills/fixtures/audio/han.wav
```

Custom LUFS:

```bash
.dependency/python/python .agents/skills/audio-loudness-normalization/scripts/normalize.py --audio .agents/skills/fixtures/audio/han.wav -t -16
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-loudness-normalization/scripts/normalize.py --audio .agents/skills/fixtures/audio/han.wav -output .agents/skills/fixtures/loudness
```
