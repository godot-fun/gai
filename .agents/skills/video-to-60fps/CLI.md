# video-to-60fps

unit tests:

```bash
.dependency/python/python .agents/skills/video-to-60fps/scripts/test_convert.py
```

Manual CLI (default output: `<video-dir>/video-to-60fps/<basename>.mp4`):

```bash
.dependency/python/python .agents/skills/video-to-60fps/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4
```

Select GPU and force UHD RIFE mode:

```bash
.dependency/python/python .agents/skills/video-to-60fps/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --gpu 0 --uhd
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-to-60fps/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-to-60fps/opening.mp4
```
