# video-remove-audio

unit tests:

```bash
.dependency/python/python .agents/skills/video-remove-audio/scripts/test_remove_audio.py
```

Manual CLI (default output: `<video-dir>/video-remove-audio/<basename>`):

```bash
.dependency/python/python .agents/skills/video-remove-audio/scripts/remove_audio.py --video .agents/skills/fixtures/video/opening.mp4
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-remove-audio/scripts/remove_audio.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-remove-audio/opening.mp4
```
