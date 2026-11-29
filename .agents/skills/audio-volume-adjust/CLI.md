# audio-volume-adjust

unit tests:

```bash
.dependency/python/python .agents/skills/audio-volume-adjust/scripts/test_adjust.py
```

Manual CLI (default output: `<audio-dir>/audio-volume-adjust/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-volume-adjust/scripts/adjust.py --audio .agents/skills/fixtures/audio/han.wav --volume -12
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-volume-adjust/scripts/adjust.py --audio .agents/skills/fixtures/audio/han.wav --volume 12 --output .agents/skills/fixtures/audio-volume-adjust
```
