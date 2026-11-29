# image-to-png

unit tests:

```bash
.dependency/python/python .agents/skills/image-to-png/scripts/test_convert.py
```

Manual CLI (default output: `<image-dir>/image-to-png/<image-name>.png`):

```bash
.dependency/python/python .agents/skills/image-to-png/scripts/convert.py --image .agents/skills/fixtures/image/tank1.jpg
```

Strip alpha (RGB output):

```bash
.dependency/python/python .agents/skills/image-to-png/scripts/convert.py --image .agents/skills/fixtures/image/tank2.jpg --strip-alpha
```

Custom output path:

```bash
.dependency/python/python .agents/skills/image-to-png/scripts/convert.py --image .agents/skills/fixtures/image/tank1.jpg -o .agents/skills/fixtures/image/image-to-png/
```
