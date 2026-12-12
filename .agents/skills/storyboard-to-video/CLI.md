# Storyboard to video CLI

From the repository root with manifest default Python. Run the test with simulated TTS and real audio processing and MP4 mixing.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/test_story.py
```

Prepare in a new directory (default storyboard-to-video beside the YAML).

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py prepare storyboard/Storyboard_Chinese.yaml voice.wav --output film
```

Create a silent MP4 from `film/timeline.json` using the approach that best suits the narration. Use the actual video path in place of `film/video.mp4`. Keep `film/voice.wav` beside the timeline.

Mix the selected track into the video along with the narration.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish film/timeline.json film/video.mp4 --bgm music/theme.wav
```

For a playlist, use a directory containing just the desired tracks in natural filename order.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish film/timeline.json film/video.mp4 --bgm film/score
```

When no suitable music is available, omit `--bgm` to generate a simple chord loop.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish film/timeline.json film/video.mp4
```

The first mix produces `film/video-bgm/final.mp4`. Subsequent mixes use `video-bgm-2`, `video-bgm-3` and so on, reusing the same narration.
