# storyboard-to-video

Run from the repository root with the IndexTTS environment. On Unix use
`.dependency/index-tts/.venv/bin/python`. Replace the example paths as needed.

```powershell
$python = ".dependency/index-tts/.venv/Scripts/python.exe"
$scripts = ".agents/skills/storyboard-to-video/scripts"
$board = "output/Storyboard_Chinese.yaml"
$voice = ".agents/skills/fixtures/audio/han.wav"

# Validate the YAML and run unit tests
& $python "$scripts/parse_storyboard.py" $board
& $python -m unittest discover -s $scripts

# Batch synthesis. Add --limit 1 for a trial.
& $python "$scripts/synthesize.py" --storyboard $board --voice $voice --fp16 --report

# Rebuild only the report or subtitles from existing WAVs
& $python "$scripts/duration_report.py" --storyboard $board --audio-dir output/han
& $python "$scripts/write_subtitles.py" --storyboard $board --audio-dir output/han
```
