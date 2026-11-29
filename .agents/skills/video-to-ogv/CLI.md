# video-to-ogv

unit tests:

```bash
.dependency/python/python .agents/skills/video-to-ogv/scripts/test_convert.py
```

Manual CLI (default output: `<video-dir>/video-to-ogv/<basename>.ogv`, intermediate: `<video-dir>/video-to-ogv/lossless/<basename>.mkv`):

```bash
.dependency/python/python .agents/skills/video-to-ogv/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-to-ogv/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-to-ogv/opening.ogv
```

Delete lossless intermediate after successful export:

```bash
.dependency/python/python .agents/skills/video-to-ogv/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --clean-lossless
```

Resample audio to 48 kHz:

```bash
.dependency/python/python .agents/skills/video-to-ogv/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --standardize
```
