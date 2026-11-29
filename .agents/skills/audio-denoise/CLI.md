# audio-denoise

unit tests:

```bash
.dependency/python/python .agents/skills/audio-denoise/scripts/test_denoise.py
```

Manual CLI (default output: `<audio-dir>/audio-denoise/<audio-name>`):

```bash
.dependency/python/python .agents/skills/audio-denoise/scripts/denoise.py --audio .agents/skills/fixtures/audio/zhu_ba_jie.wav
```

Custom output path:

```bash
.dependency/python/python .agents/skills/audio-denoise/scripts/denoise.py --audio .agents/skills/fixtures/audio/zhu_ba_jie.wav --output .agents/skills/fixtures/denoise
```
