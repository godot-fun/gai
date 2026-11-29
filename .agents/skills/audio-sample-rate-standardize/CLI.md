# audio-sample-rate-standardize

unit tests:

```bash
.dependency/python/python .agents/skills/audio-sample-rate-standardize/scripts/test_standardize.py
```

Manual CLI (default output: `<audio-dir>/audio-sample-rate-standardize/<name>.wav`):

```bash
.dependency/python/python .agents/skills/audio-sample-rate-standardize/scripts/standardize.py --audio .agents/skills/fixtures/audio/han.wav
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-sample-rate-standardize/scripts/standardize.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/sample-rate
```
