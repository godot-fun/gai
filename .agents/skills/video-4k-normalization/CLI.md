# video-4k-normalization

unit tests:

```bash
.dependency/python/python .agents/skills/video-4k-normalization/scripts/test_normalize.py
```

Manual CLI (default output: `<video-dir>/video-4k-normalization/<basename>.mp4`):

```bash
.dependency/python/python .agents/skills/video-4k-normalization/scripts/normalize.py --video .agents/skills/fixtures/video/opening.mp4
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-4k-normalization/scripts/normalize.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-4k-normalization/opening.mp4
```
