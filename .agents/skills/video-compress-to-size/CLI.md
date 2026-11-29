# video-compress-to-size

unit tests:

```bash
.dependency/python/python .agents/skills/video-compress-to-size/scripts/test_compress.py
```

Manual CLI (default output: `<video-dir>/video-compress-to-size/<basename>.mp4`):

```bash
.dependency/python/python .agents/skills/video-compress-to-size/scripts/compress.py --video .agents/skills/fixtures/video/opening.mp4 --max-size 1MB
```

Bare numbers mean MB:

```bash
.dependency/python/python .agents/skills/video-compress-to-size/scripts/compress.py --video .agents/skills/fixtures/video/opening.mp4 --max-size 50
```

Force CPU two-pass:

```bash
.dependency/python/python .agents/skills/video-compress-to-size/scripts/compress.py --video .agents/skills/fixtures/video/opening.mp4 --max-size 50MB --cpu
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-compress-to-size/scripts/compress.py --video .agents/skills/fixtures/video/opening.mp4 --max-size 50MB --output .agents/skills/fixtures/video/video-compress-to-size/opening.mp4
```
