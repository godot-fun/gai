# audio-to-ogg

unit tests:

```bash
.dependency/python/python .agents/skills/audio-to-ogg/scripts/test_convert.py
```

Manual CLI (default output: `<audio-dir>/audio-to-ogg/<basename>.ogg`):

```bash
.dependency/python/python .agents/skills/audio-to-ogg/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav
```

Lower quality for smaller files:

```bash
.dependency/python/python .agents/skills/audio-to-ogg/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav -q 4
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-to-ogg/scripts/convert.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/audio/audio-to-ogg/han.ogg
```
