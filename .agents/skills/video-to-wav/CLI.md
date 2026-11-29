# video-to-wav

unit tests:

```bash
.dependency/python/python .agents/skills/video-to-wav/scripts/test_convert.py
```

Manual CLI (default output: `<video-dir>/video-to-wav/<basename>.wav`):

```bash
.dependency/python/python .agents/skills/video-to-wav/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4
```

Explicit audio track (0-based):

```bash
.dependency/python/python .agents/skills/video-to-wav/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --track 0
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-to-wav/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-to-wav/opening.wav
```
