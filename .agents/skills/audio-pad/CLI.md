# audio-pad

unit tests:

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/test_pad.py
```

Manual CLI (default output: `<audio-dir>/audio-pad/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio .agents/skills/fixtures/audio/han.wav
```

Both sides with one duration:

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio .agents/skills/fixtures/audio/han.wav -p 0.2
```

Per-side durations (0 disables a side):

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio .agents/skills/fixtures/audio/han.wav -pi 0.1 -po 0
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio .agents/skills/fixtures/audio/han.wav --output tmp/pad
```
