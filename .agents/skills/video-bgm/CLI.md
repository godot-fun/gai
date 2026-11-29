# video-bgm

Unit tests:

```bash
.dependency/python/python .agents/skills/video-bgm/scripts/test_add_bgm.py
```

Add a background-audio folder (default output: `<video-dir>/video-bgm/<basename>`):

```bash
.dependency/python/python .agents/skills/video-bgm/scripts/add_bgm.py --video .agents/skills/fixtures/video/opening.mp4 --audio path/to/music-folder
```

Add a folder of audio files in natural filename order:

```bash
.dependency/python/python .agents/skills/video-bgm/scripts/add_bgm.py --video .agents/skills/fixtures/video/opening.mp4 --audio path/to/music-folder
```

Custom output path:

```bash
.dependency/python/python .agents/skills/video-bgm/scripts/add_bgm.py --video .agents/skills/fixtures/video/opening.mp4 --audio path/to/music-folder --output .agents/skills/fixtures/video/video-bgm/opening.mp4
```
