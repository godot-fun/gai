---
name: ai-music-to-srt
description: Transcribes a song or other audio recording into a timed SRT lyric/subtitle file locally through a standard-library Python wrapper around native SenseVoice Small F16 GGUF FunASR llama.cpp runtimes, preferring cross-vendor Vulkan GPU acceleration and automatically falling back to CPU, with FSMN-VAD speech segmentation, converting non-PCM16 inputs with FFmpeg. Pass a canonical lyrics file with --lyrics to replace recognition text with the exact lyric wording and get a corrected, line-level SRT. Use when the user wants timed lyrics, song subtitles, an SRT file with timestamps, or to know when singing/speech starts and ends in an audio file.
---

# AI Music to SRT

Run the bundled standard-library Python wrapper, which validates input, converts non-PCM16 audio to a temporary PCM16 WAV with FFmpeg, invokes native `llama-funasr-sensevoice --srt`, and writes a clean UTF-8 SRT file beside the input. Prefer the Vulkan runtime for NVIDIA, AMD, or Intel GPUs and automatically retry with CPU when Vulkan is unavailable. Do not use CUDA, PyTorch, FunASR Python, or a remote API.

With `--lyrics`, recognition is only used for **timing**: the script aligns each canonical lyric line to the recognized audio (character-level global alignment plus interpolation for unanchored lines) and writes the exact lyric wording, one lyric line per SRT entry.

## Rules

Read and follow [AGENTS.md](../AGENTS.md) before running commands.

- Run `.agents/skills/ai-music-to-srt/scripts/music_to_srt.py` through the default `python` manifest entry. Do not invoke the native binary by hand.
- Let the wrapper try `funasr-llamacpp-gpu` first with the Vulkan backend and fall back to `funasr-llamacpp-cpu`. Do not use CUDA, FunASR Python, PyTorch, ONNX, or host tools.
- Load `sensevoice-small-f16.gguf` and `fsmn-vad.gguf` only from the `sensevoice-small-gguf` manifest model directory.
- Process exactly one audio file per invocation. Repeat the command for multiple files.
- Accept common audio containers (wav / mp3 / flac / ogg / ...): the wrapper converts anything that is not uncompressed PCM16 WAV to a temporary PCM16 WAV, so a separate `audio-to-wav` step is not required.
- Always run with VAD segmentation (`--vad` is built into the wrapper) so each SRT entry marks when speech or singing actually starts and ends.
- When the user provides the original lyrics, always pass them with `--lyrics` — never hand-edit the recognized text into the SRT.
  - `.txt`: one lyric line per line (section tags like `[Verse 1]` and blank lines are ignored).
  - `.md`: lines under a `## lyrics` heading are used (the layout written by the `ai-text-to-music` skill's 歌词.md); without that heading the whole file is treated like `.txt`.
- `--lyrics` automatically switches VAD segmentation to 3000 ms so lines get fine timing anchors. Override with `--max-seg-ms` only when alignment looks too coarse.
- The SRT file is the artifact. Progress and timing lines go to stderr; stdout is the SRT content only.
- Never overwrite or modify the source audio.

## Output

Default output path: `<audio-dir>/ai-music-to-srt/<basename>.srt`.

- Without `--lyrics`: one entry per VAD segment (`HH:MM:SS,mmm --> HH:MM:SS,mmm`), blocks without letters or digits dropped, entries renumbered.
- With `--lyrics`: one entry per lyric line, in lyric-file order, with the exact lyric text and aligned timestamps. Extra ad-libs (Oh / Yeah / 啦啦啦) and an outro reprise that are not in the lyric file are not emitted; lines the recognizer missed are interpolated between neighbouring anchors.

Timestamps are line-level, not per word; with `--lyrics` expect roughly ±0.5 s (occasionally up to ~1–2 s) around the true line start. Singing transcription without `--lyrics` is approximate — expect homophone errors on lyrics.

## Usage

Recognized text only:

```powershell
.dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio C:\path\song.wav
```

Corrected lyrics from the original lyric file (recommended when lyrics exist):

```powershell
.dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio C:\path\song.wav --lyrics C:\path\lyrics.txt
.dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio C:\path\song.mp3 --lyrics C:\path\歌词.md --output C:\path\song.srt
```

Other flags:

```powershell
.dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio C:\path\song.wav --max-seg-ms 10000
.dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio C:\path\song.wav --cpu
```

Use `--cpu` only when the user explicitly requests CPU or Vulkan troubleshooting requires bypassing GPU acceleration. See [CLI.md](CLI.md) for tests and copy-paste commands.

## Report

Report the written SRT path and summarize the subtitle content (or show the SRT when it is short). When `--lyrics` was used, say that the timing comes from local ASR alignment and is line-level; without `--lyrics`, mention that sung lyrics may contain recognition errors.

## Troubleshooting

- Invalid / unsupported audio: confirm the file is a supported audio extension; the wrapper converts everything else through FFmpeg.
- Lyrics file not found / unsupported type: `--lyrics` accepts `.txt` and `.md` only.
- `none of the lyric lines could be matched in the audio`: the lyric file does not match the recording (wrong song, wrong language, or instrumental-only audio) — check the input instead of forcing it.
- Vulkan fallback: update the GPU driver and confirm it exposes a Vulkan device; use `--cpu` to bypass Vulkan deliberately.
- No segments detected: the audio has no speech-like content (pure instrumental or silence); the wrapper exits with an error instead of writing an empty file.
- Slow inference: F16 prioritizes fidelity and uses more memory than Q8.
- Missing runtime: verify both `.dependency/funasr-llamacpp-gpu/llama-funasr-sensevoice.exe` and the CPU runtime exist.
- Missing model: verify both GGUF files exist under `.dependency/sensevoice-small-gguf/model/`.
