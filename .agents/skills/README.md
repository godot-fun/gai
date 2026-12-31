# Skills

Hand-written catalog of the skills in this directory — for people and other agents. The app builds its own index from the skill folders instead, grouped into `Workspace skills` then `Built-in skills`, so it never reads this file.

Batch asset tools — run from repo root; use each skill's bundled script when it has one; never overwrite sources. Dependencies: [AGENTS.md](AGENTS.md). Behavior: each skill's `SKILL.md`; commands and flags: its `CLI.md`.

## Categories

| Category | Pipeline | Skills |
|----------|----------|--------|
| [AI](#ai) | Text-to-music, text-to-speech, music-to-SRT | 3 skills |
| [Audio](#audio) | to-wav → trim → loudness → export / transcription | 10 skills |
| [Image](#image) | to-png → inpaint → split → background → trim / resize | 9 skills |
| [Video](#video) | lyric MV / mute / wav / split / BGM → 60fps → 4K → merge → compress / MP4 / OGV → publish | 14 skills |
| [Storyboard](#storyboard) | Storyboard → narrated video or external clips → post-production | 4 skills |
| [Other](#other) | Naming, Git, Godot diagnostics | 5 skills |

## AI

| Skill | Purpose |
|-------|---------|
| [ai-text-to-music](ai-text-to-music/SKILL.md) | Style tags + lyrics → complete vocal song (YuE2 via yue2.cpp server; 48 kHz MP3 at 320 kbps or WAV + ABC score) |
| [ai-text-to-speech](ai-text-to-speech/SKILL.md) | Text → speech with voice clone (IndexTTS2; single-line / trial) |
| [ai-music-to-srt](ai-music-to-srt/SKILL.md) | Song / audio → timed SRT lyrics or subtitles with SenseVoice Small + FSMN-VAD; prefers Vulkan GPU and falls back to CPU; `--lyrics` aligns a canonical lyric file line by line |

## Audio

Batch audio cleanup for SFX / VO / BGM — convert, shape edges, clean noise, normalize, then export.

```
Source audio
    ↓
① audio-to-wav — working format (WAV recommended)
    ↓
② audio-trim — trim leading/trailing silence
    ↓
③ audio-split — cut / splice (optional)
    ↓
④ audio-pad — add lead-in / tail silence (optional)
    ↓
⑤ audio-denoise — denoise (optional)
    ↓
⑥ audio-fade — fade in/out (optional)
    ↓
⑦ audio-loudness-normalization  ·or·  audio-volume-adjust
    ↓
⑧ audio-sample-rate-standardize — 44100 / 48000 Hz WAV
    ↓
⑨ audio-to-ogg — export (BGM)  ·or·  keep WAV
```

| Skill | Purpose |
|-------|---------|
| [audio-to-wav](audio-to-wav/SKILL.md) | Audio → WAV |
| [audio-trim](audio-trim/SKILL.md) | Trim leading/trailing silence |
| [audio-pad](audio-pad/SKILL.md) | Add leading/trailing silence (inverse of trim) |
| [audio-split](audio-split/SKILL.md) | Split at a timestamp |
| [audio-denoise](audio-denoise/SKILL.md) | Denoise |
| [audio-fade](audio-fade/SKILL.md) | Fade in/out |
| [audio-loudness-normalization](audio-loudness-normalization/SKILL.md) | LUFS loudness normalize |
| [audio-volume-adjust](audio-volume-adjust/SKILL.md) | Fixed dB gain (alternative) |
| [audio-sample-rate-standardize](audio-sample-rate-standardize/SKILL.md) | Standardize to 44100 / 48000 Hz WAV |
| [audio-to-ogg](audio-to-ogg/SKILL.md) | Audio → OGG (BGM) |
| [audio-to-text](audio-to-text/SKILL.md) | Local PCM16 WAV transcription with SenseVoice Small; prefers Vulkan GPU and automatically falls back to CPU |

## Image

AI art and sprite sheets — convert to PNG, clean watermarks, split grids, remove backgrounds, then trim / resize / rename.

```
Source image (AI art / sprite sheet)
    ↓
① image-to-png (optional)
    ↓
② image-inpaint-region — LaMa local inpaint (optional)
    ↓
③ image-sprite-sheet-split — grid → frames (optional)
    ↓
④ image-remove-white-background — flat white / green / magenta
   ·or·  image-remove-background — complex / photo (rembg)
   ·or·  image-region-remove-key-color-app — paint region (manual)
    ↓
⑤ image-trim — borders / transparent padding (optional)
    ↓
⑥ image-resize — target width × height (optional)
    ↓
⑦ file-naming-normalization (optional)
```

| Skill | Purpose |
|-------|---------|
| [image-to-png](image-to-png/SKILL.md) | Image → PNG |
| [image-inpaint-region](image-inpaint-region/SKILL.md) | Local region inpainting with LaMa (IOPaint) |
| [image-sprite-sheet-split](image-sprite-sheet-split/SKILL.md) | Split sprite sheet grid → individual frame PNGs |
| [image-remove-white-background](image-remove-white-background/SKILL.md) | Remove flat white / green / magenta backgrounds (color key; default `global` mode; also `border` / `center` / `both`) |
| [image-remove-background](image-remove-background/SKILL.md) | Remove background / image → transparent PNG (AI matting) |
| [image-region-remove-key-color-app](image-region-remove-key-color-app/SKILL.md) | Manual Gradio app: paint a region, remove key-color only inside that selection |
| [image-trim](image-trim/SKILL.md) | Trim transparent or solid-color borders (preserve aspect ratio by default) |
| [image-resize](image-resize/SKILL.md) | Resize to explicit width × height (fit / fill / exact; ImageMagick) |
| [image-to-text](image-to-text/SKILL.md) | Local image description / OCR with Qwen3.8-27B; automatically prefers Vulkan GPU and falls back to CPU |

## Video

Veo / Gemini cutscenes and UI clips — optionally mute or rip audio, upscale / normalize / merge, compress to a size cap, then export Godot-ready OGV. Publish pack for multi-platform release.

```
Source video (Veo / Gemini generated)
    ↓
① video-to-wav — extract audio (optional)
   ·or·  video-remove-audio — mute (optional)
   ·or·  video-cut — cut into two parts (optional)
   ·or·  video-bgm — add looping background audio (optional)
    ↓
② video-to-60fps — RIFE interpolate to 60fps at source res (optional; skip if already 60)
    ↓
③ video-to-4k — upscale to 4K master (optional; keeps fps)
    ↓
④ video-4k-normalization — unify color / fps before merge (optional)
    ↓
⑤ video-merge — random 0.5s xfade (optional)
   ·or·  video-merge-gpu — same, GPU HEVC only (no CPU fallback)
    ↓
⑥ video-compress-to-size — re-encode under max size (optional; GPU preferred)
    ↓
⑦ video-to-mp4 — compatible H.264/AAC export (optional)
   ·or·  video-to-ogv — Godot export
```

| Skill | Purpose |
|-------|---------|
| [video-to-wav](video-to-wav/SKILL.md) | Extract audio track → WAV |
| [video-remove-audio](video-remove-audio/SKILL.md) | Remove all audio / mute video (stream copy) |
| [video-cut](video-cut/SKILL.md) | Cut one video into two precisely timed MP4 parts |
| [video-download](video-download/SKILL.md) | Download one Bilibili video through GAI Web and mux separate tracks into MP4 |
| [video-generate](video-generate/SKILL.md) | Requires a user-specified video title, music and timed SRT → 4K lyric MV, clean master and multi-ratio covers |
| [video-bgm](video-bgm/SKILL.md) | Add one or more background audio tracks to a video |
| [video-to-60fps](video-to-60fps/SKILL.md) | Interpolate → 60fps at source resolution (Video2X RIFE; skip if already 60) |
| [video-to-4k](video-to-4k/SKILL.md) | Upscale → unified 4K H.265 Main10 master, source fps kept (Video2X + FFmpeg) |
| [video-4k-normalization](video-4k-normalization/SKILL.md) | Normalize mixed clips → merge-safe 4K60 Main10 BT.709 SDR (FFmpeg; HDR tone-mapped) |
| [video-merge](video-merge/SKILL.md) | Merge folder of clips → one MP4 with random 0.5s xfade transitions (CPU `libx265`) |
| [video-merge-gpu](video-merge-gpu/SKILL.md) | Same merge, GPU HEVC only (`hevc_nvenc` / `hevc_amf` / `hevc_qsv`; no CPU fallback) |
| [video-compress-to-size](video-compress-to-size/SKILL.md) | Re-encode under a max file size (GPU VBR preferred; CPU two-pass fallback) |
| [video-to-mp4](video-to-mp4/SKILL.md) | Video → compatible H.264/AAC MP4 |
| [video-to-ogv](video-to-ogv/SKILL.md) | Video → OGV |
| [video-publish](video-publish/SKILL.md) | Video uploads to YouTube, Bilibili, Douyin, TikTok, 小红书, 微信视频号 and 快手. Articles and posts on Zhihu, V2EX, Reddit and X. 微博 and 微头条 use existing covers with Bilibili and Douyin links respectively. 头条图文 on explicit request only. YouTube links with short teasers on Facebook, Instagram, X, Threads and LinkedIn |

## Storyboard

Create a narrated video from a storyboard and voice sample, or process external clips individually before merging.

```
Dialogue / narration
    ↓
① storyboard-lines — Storyboard_<Language>.yaml (dialogue, emotion, weight, one per language)
    ├─ storyboard-to-video + voice sample → timed narration → visuals and music → final MP4
    └─ external clips
          ↓
       ② Generate AI video (external; from prompts)
          ↓
       ③ video-remove-audio — mute (drop source track before mux)
          ↓
       ④ video-to-60fps — RIFE interpolate to 60fps at source res (optional; skip if already 60)
          ↓
       ⑤ video-to-4k → Video/
          ↓
       ⑥ video-4k-normalization (optional)
    ↓
⑦ video-merge ·or· video-merge-gpu → final film
    ↓
⑧ video-compress-to-size — re-encode under max size (optional)
    ↓
⑨ video-publish — upload videos and publish articles
```

| Skill | Purpose |
|-------|---------|
| [storyboard-lines](storyboard-lines/SKILL.md) | Dialogue → one YAML storyboard per language with IndexTTS2 emotions (multilingual lines) |
| [storyboard-to-video](storyboard-to-video/SKILL.md) | YAML + voice sample → narration, JSON timeline and a video with synchronized visuals and music |
| [html-text-to-animation](html-text-to-animation/SKILL.md) | Text, scripts, or narration → self-contained styled HTML animation |
| [html-animation-to-video](html-animation-to-video/SKILL.md) | HTML animation → MP4 (fullscreen screen capture + NVENC, no frame files) |

## Other

| Skill | Purpose                                     |
|-------|---------------------------------------------|
| [file-naming-normalization](file-naming-normalization/SKILL.md) | Filename → kebab-case                       |
| [git-commit-message](git-commit-message/SKILL.md) | Commit message                              |
| [github-commit-push](github-commit-push/SKILL.md) | Commit changes and push to GitHub           |
| [github-release-notes](github-release-notes/SKILL.md) | Release notes from the previous GitHub release to HEAD |
| [godot-warning-fix](godot-warning-fix/SKILL.md) | Audit GDScript warnings and Godot shutdown leaks, repair ownership and verify with tests |
