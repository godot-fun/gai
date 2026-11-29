# video-to-4k

unit tests:

```bash
.dependency/python/python .agents/skills/video-to-4k/scripts/test_convert.py
```

Manual CLI (default output: `<video-dir>/video-to-4k/<basename>.mp4`, intermediate: `<video-dir>/video-to-4k/upscaled/<basename>.mkv`):

```bash
.dependency/python/python .agents/skills/video-to-4k/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4
```

Anime / cartoon content:

```bash
.dependency/python/python .agents/skills/video-to-4k/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --anime
```

Delete upscaled intermediate after successful export:

```bash
.dependency/python/python .agents/skills/video-to-4k/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --clean-upscaled
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-to-4k/scripts/convert.py --video .agents/skills/fixtures/video/opening.mp4 --output .agents/skills/fixtures/video/video-to-4k/opening.mp4
```
