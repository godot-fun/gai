# Storyboard to video CLI

From the repository root with manifest default Python. Run the test with simulated TTS and real audio processing and MP4 mixing.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/test_story.py
```

Prepare beside the YAML in a folder named after its stem. If the folder already contains files, use the printed timeline path and its parent (run-2, run-3, etc.) for all subsequent steps.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py prepare storyboard/Storyboard_Chinese.yaml voice.wav
```

Create a silent MP4 from `storyboard/Storyboard_Chinese/timeline.json` using the approach that best suits the narration. Use the actual video path in place of `storyboard/Storyboard_Chinese/video.mp4`. Keep `storyboard/Storyboard_Chinese/voice.wav` beside the timeline.

Have the AI compose and synthesize a new score for this video. Save it as `score.wav` beside the current timeline. The mixer requires this file and accepts no external music path or playlist.

```powershell
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish storyboard/Storyboard_Chinese/timeline.json storyboard/Storyboard_Chinese/video.mp4
```

The first mix produces `storyboard/Storyboard_Chinese/video-bgm/final.mp4`. Subsequent mixes use `video-bgm-2`, `video-bgm-3` and so on, reusing the same narration.
