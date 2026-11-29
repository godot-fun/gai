# video-merge

unit tests:

```bash
.dependency/python/python .agents/skills/video-merge/scripts/test_merge.py
```

Manual CLI (default output: `<folder>/video-merge/<folder-name>.mp4`):

```bash
.dependency/python/python .agents/skills/video-merge/scripts/merge.py --folder .agents/skills/fixtures/video
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-merge/scripts/merge.py --folder .agents/skills/fixtures/video --output tmp/video/video-merge/final.mp4
```
