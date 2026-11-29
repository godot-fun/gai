# storyboard-tts

unit tests (default python):

```bash
.dependency/python/python .agents/skills/storyboard-tts/scripts/test_parse_storyboard.py
.dependency/python/python .agents/skills/storyboard-tts/scripts/test_write_subtitles.py
```

IndexTTS batch driver (requires populated `index-tts`; not default `python`):

Unix: `.dependency/index-tts/.venv/bin/python`

```bash
.dependency/index-tts/.venv/Scripts/python.exe .agents/skills/storyboard-tts/scripts/synthesize.py --storyboard path/to/storyboard.md --voice .agents/skills/fixtures/audio/han.wav --fp16 --limit 1 --report
```

Subtitles only (existing WAVs, default python):

```bash
.dependency/python/python .agents/skills/storyboard-tts/scripts/write_subtitles.py --storyboard path/to/storyboard.md --audio-dir path/to/output-root
```
