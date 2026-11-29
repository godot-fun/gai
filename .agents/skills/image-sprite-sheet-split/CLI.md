# image-sprite-sheet-split

unit tests:

```bash
.dependency/python/python .agents/skills/image-sprite-sheet-split/scripts/test_split_frames.py
```

Manual CLI (default output: `<image-dir>/image-sprite-sheet-split/<sheet-stem>/`):

```bash
.dependency/python/python .agents/skills/image-sprite-sheet-split/scripts/split_frames.py --image .agents/skills/fixtures/image/tank1.jpg --grid 1x1
```

4×4 grid:

```bash
.dependency/python/python .agents/skills/image-sprite-sheet-split/scripts/split_frames.py --image sheet.png --grid 4x4
```

3×6 grid:

```bash
.dependency/python/python .agents/skills/image-sprite-sheet-split/scripts/split_frames.py --image sheet.png --grid 6x3
```

Custom output root:

```bash
.dependency/python/python .agents/skills/image-sprite-sheet-split/scripts/split_frames.py --image sheet.png --grid 4x4 -o image/effects/frames/
```
