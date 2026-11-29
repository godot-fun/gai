# audio-fade

unit tests:

```bash
.dependency/python/python .agents/skills/audio-fade/scripts/test_fade.py
```

Manual CLI (default output: `<audio-dir>/audio-fade/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-fade/scripts/fade.py --audio .agents/skills/fixtures/audio/han.wav -fi 2 -fo 2
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-fade/scripts/fade.py --audio .agents/skills/fixtures/audio/han.wav --output .agents/skills/fixtures/fade
```
