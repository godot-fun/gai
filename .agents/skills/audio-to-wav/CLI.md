# audio-to-wav

unit tests:

```bash
.dependency/python/python .agents/skills/audio-to-wav/scripts/test_convert.py
```

Manual CLI (default output: `<audio-dir>/audio-to-wav/<basename>.wav`):

```bash
.dependency/python/python .agents/skills/audio-to-wav/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav
```

Force 16-bit PCM:

```bash
.dependency/python/python .agents/skills/audio-to-wav/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav -b 16
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-to-wav/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/audio/audio-to-wav/han.wav
```
