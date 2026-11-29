# video-merge-gpu

unit tests:

```bash
.dependency/python/python .agents/skills/video-merge-gpu/scripts/test_merge.py
```

Manual CLI (default output: `<folder>/video-merge-gpu/<folder-name>.mp4`):

```bash
.dependency/python/python .agents/skills/video-merge-gpu/scripts/merge.py --folder .agents/skills/fixtures/video
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-merge-gpu/scripts/merge.py --folder .agents/skills/fixtures/video --output .agents/skills/fixtures/video/video-merge-gpu/final.mp4
```
