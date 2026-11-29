# image-resize

unit tests:

```bash
.dependency/python/python .agents/skills/image-resize/scripts/test_resize.py
```

Manual CLI (default output: `<image-dir>/image-resize/<image-name>`):

```bash
.dependency/python/python .agents/skills/image-resize/scripts/resize.py --image .agents/skills/fixtures/image/tank1.jpg --width 128 --height 128
```

Cover mode (center crop to exact size):

```bash
.dependency/python/python .agents/skills/image-resize/scripts/resize.py --image .agents/skills/fixtures/image/tank1.jpg --width 128 --height 128 --mode fill
```

Custom output path:

```bash
.dependency/python/python .agents/skills/image-resize/scripts/resize.py --image .agents/skills/fixtures/image/tank1.jpg --width 64 --height 64 --output .agents/skills/fixtures/image/image-resize/
```
