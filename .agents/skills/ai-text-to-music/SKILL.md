---
name: ai-text-to-music
description: >-
  Generate a complete vocal song from style tags and section-tagged lyrics with
  YuE2 (yue2.cpp server, 48 kHz stereo, ABC score + MP3 or WAV). Use when the user wants
  to make a song with YuE2, set lyrics to music, compose a full vocal track, or
  generate music from lyrics and style tags.
---

# AI Text-to-Music (YuE2)

Turn **style tags** and **section-tagged lyrics** into a complete **vocal song** (48 kHz stereo MP3 at 320 kbps by default) with **[YuE2](https://github.com/multimodal-art-projection/YuE)** running on the `yue2.cpp` HTTP server.

## Rules

When this skill applies, read and follow [AGENTS.md](../AGENTS.md) — run scripts as documented, install missing tools into `.dependency/`.

- Run `run_song.py` at `.agents/skills/ai-text-to-music/scripts/run_song.py` through the **default `python`** manifest entry (`.dependency/python/`, standard library only). Never use host `python`, `py`, `python3`, or any interpreter outside `.dependency/`.
- Do not hand-write HTTP calls, `curl` posts or raw `yue-server` command lines — use the bundled script.
- The engine is the `yue2-studio` entry of `.dependency/manifest.json`: the compiled `yue-server.exe` shipped inside the **YuE2 Studio** portable app (source: [timoncool/YuE2-Studio](https://github.com/timoncool/YuE2-Studio), MIT).
- `populated: false` or missing weights is not a reason to skip. Run **Setup** first, set `populated: true`, retry the same command.
- **Never overwrite sources or earlier takes.** `generate` refuses an output directory that already holds `track*.mp3` or `track*.wav`; pass `-o <new dir>` for another take.
- `--lyrics` takes the words themselves (`.txt`/`.md` paths are read as lyrics files: plain text, or the `## lyrics` section of a Markdown file). Every song of one `generate` call lands in the same output directory as `track00_<genre>.mp3`, `track01_<genre>.mp3`, …

## Setup (first run)

From project root. Needs ~10 GB free disk.

### 1. Prerequisites

- Windows 10/11 x64 (the studio also ships Linux/macOS builds, untested by this skill)
- NVIDIA GPU (CUDA; driver 580+ for the CUDA 13 backend), AMD/Intel GPU (Vulkan) or no GPU (CPU, many times slower)
- `curl` + `unzip`; default `python` (standard library only)

### 2. Download YuE2 Studio portable (compiled `yue-server.exe`)

```bash
mkdir -p .dependency/yue2-studio
curl -L -o .dependency/yue2-studio/studio.zip https://github.com/timoncool/YuE2-Studio/releases/download/v6.0.0/YuE2-Studio-6.0.0-portable-windows-x64.zip
curl -L -o .dependency/yue2-studio/SHA256SUMS.txt https://github.com/timoncool/YuE2-Studio/releases/download/v6.0.0/SHA256SUMS.txt
sha256sum .dependency/yue2-studio/studio.zip
unzip -q .dependency/yue2-studio/studio.zip -d .dependency/yue2-studio
```

The archive extracts at its root: confirm `.dependency/yue2-studio/resources/yue2-cpp/yue-server.exe` exists (with `ggml*.dll`, `cuda12/ggml-cuda.dll`, `cuda13/ggml-cuda.dll`, `ggml-vulkan.dll`, `ggml-cpu-*.dll` and the Visual C++ runtime beside it).

### 3. Download the GGUF weights (full precision)

The native BF16 backbone and the F32 VAE, pinned revision of [Serveurperso/YuE2-GGUF](https://huggingface.co/Serveurperso/YuE2-GGUF). Full precision, no quantization — the reference weights:

```bash
mkdir -p .dependency/yue2-studio/data/models/yue2-cpp
curl -L -o .dependency/yue2-studio/data/models/yue2-cpp/YuE2-3B-BF16.gguf https://huggingface.co/Serveurperso/YuE2-GGUF/resolve/e630f2b8f6aedf8254c3186438633c1b5eeaf80a/YuE2-3B-BF16.gguf
curl -L -o .dependency/yue2-studio/data/models/yue2-cpp/YuE2-Vae-F32.gguf https://huggingface.co/Serveurperso/YuE2-GGUF/resolve/e630f2b8f6aedf8254c3186438633c1b5eeaf80a/YuE2-Vae-F32.gguf
```

Expected sizes: `YuE2-3B-BF16.gguf` 7.17 GB, `YuE2-Vae-F32.gguf` 530 MB.

The BF16 backbone needs roughly 24 GB VRAM with `--keep-loaded` (a 24 GB card runs it); this skill uses only these two files and does not install quantized backbones.

If Hugging Face is slow, replace `huggingface.co` with `hf-mirror.com` in the URLs.

### 4. cuBLAS DLLs (NVIDIA only, first engine start)

The CUDA backend links against NVIDIA's cuBLAS; the studio downloads these once on first start, a headless install must place them by hand next to `yue-server.exe`:

```bash
curl -L -o .dependency/yue2-studio/cublas.zip https://developer.download.nvidia.com/compute/cuda/redist/libcublas/windows/x86_64/libcublas-windows-x86_64-13.5.1.27-archive.zip
unzip -j -o .dependency/yue2-studio/cublas.zip "*/bin/x64/cublas64_13.dll" "*/bin/x64/cublasLt64_13.dll" -d .dependency/yue2-studio/resources/yue2-cpp
```

On CUDA 12 drivers (older cards) use `cublas64_12.dll` / `cublasLt64_12.dll` from the matching `libcublas` release instead. Skip this step when `doctor` already lists both `cublas64_*.dll` and `cublasLt64_*.dll`.

### 5. Register the manifest entry

```json
"yue2-studio": {
  "populated": true,
  "bin": ".dependency/yue2-studio/resources/yue2-cpp/yue-server.exe",
  "model": ".dependency/yue2-studio/data/models/yue2-cpp"
}
```

### 6. Verify

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py doctor
```

Prints the engine version, its backend directory, the DLLs it finds, both weight files with their sizes and whether a server is up; exits non-zero while something is missing. The first `generate` starts the engine (BF16 weights load in a few seconds on CUDA) and leaves it running for the next take.

## Quick Start

**Style + lyrics → MP3** (default output: `<current-dir>/ai-text-to-music/`, or `<lyrics-file-dir>/ai-text-to-music/` when `--lyrics` is a file):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, warm piano pop, expressive female voice, acoustic piano, rounded bass and light drums, 88 BPM" --lyrics "[Verse]\nNeon fades along the lane\nFootsteps keep the time of rain\n\n[Chorus]\nLet the day come into view\nEvery road begins with you"
```

The example produces `track00_warm-piano-pop.mp3` (48 kHz stereo), `track00_warm-piano-pop.score.abc` (the ABC score the model composed), `track00_warm-piano-pop.replay.json` (semantic codes + seeds), `track00_warm-piano-pop.latent.f32`, `report.json`.

Two acoustic variations of the same song:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, jazz-funk, warm lead vocal, Rhodes piano, 104 BPM" --lyrics "[Verse]\n..." -o tmp/take1 --variations 2
```

Several different songs from the same style + lyrics, each with its own random seed; all of them land in the same output directory as `track00_pop.mp3` … `track09_pop.mp3`:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\n..." -o tmp/songs --count 10
```

Lyrics from a file — `--lyrics <path>` reads it and puts the default output directory beside it (`<lyrics-file-dir>/ai-text-to-music/`):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, city pop, bright female vocal, 112 BPM" --lyrics songs/anthem/歌词.md --count 5
```

By default no seed is passed: every request sends `lm_seed: -1, seed: -1` and the engine draws a fresh random seed for each song. The resolved seeds are printed and saved in `report.json` / `trackNN_<genre>.replay.json`; pass one back as `--seed <n>` to reproduce that song.

Explicit output directory (required for a second take: existing `track*.mp3` or `track*.wav` is refused):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, city pop, bright female vocal, 112 BPM" --lyrics "[Verse]\n..." -o tmp/take2
```

Stop the engine when done (optional; it stays loaded for the next call):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py stop
```

## Input format

### `--style` — comma-separated tags

Language first (`English` or `Mandarin`), then genre, instruments, mood, vocal gender, vocal tone, tempo (`112 BPM`). Put only how the song sounds, never the story. The second tag supplies the genre in every track filename. Spaces and unsafe characters become hyphens, so `Mandarin, city pop, bright female vocal` produces `track00_city-pop.mp3`. Negative tags such as `no guitar` work.

```text
English, jazz-funk, warm lead vocal, Rhodes piano, electric bass, tight drums, upbeat, 104 BPM
```

### `--lyrics` — section tags on their own line, blank line between sections

`[Intro]`, `[Verse]`, `[Pre-Chorus]`, `[Chorus]`, `[Bridge]`, `[Outro]`. Write every returning chorus out in full — `(repeat chorus)` and `x2` get sung. Only words that should be sung: no titles, no `(drums build here)` notes, no hyphenated syllables. Keep a section to roughly 4–6 lines, keep repeated lines at the same syllable count, and match the lyric language to the `style` language.

```text
[Verse]
Neon fades along the lane
Footsteps keep the time of rain

[Chorus]
Let the day come into view
Every road begins with you
```

Literal `\n` in `--lyrics` is converted to a real newline, so the whole value fits on one command line.

## Defaults

| Option | Default | Notes |
|---|---|---|
| `--style` | required | Style tags; language first |
| `--lyrics` | required | Section-tagged lyrics (`\n` accepted), or a `.txt` / `.md` lyrics file path |
| `-o` / `--output` | `<lyrics-file-dir>/ai-text-to-music/` for a lyrics file, `<current-dir>/ai-text-to-music/` for lyrics text | Output directory for every `track*.mp3` or `track*.wav`, `track*.score.abc`, `report.json`; existing `track*.mp3` or `track*.wav` is refused |
| `--variations` | `1` | `synth_batch_size` 1–9: same score and codes, another acoustic noise (`seed + j`) |
| `--count` | `1` | Different songs from one style + lyrics: each runs as its own job, all land in the same `<output>/` directory as consecutive `trackNN_<genre>.mp3`, each with its own seed |
| `--seed` | `-1` (random) | Base `lm_seed` / `seed`. `-1` (default) asks the engine to draw a random seed for every song, printed and saved in `report.json`; an explicit `N` is deterministic, song i uses `N + i` |
| `cot` | `full` | Compose a chord-annotated ABC score first, then render |
| `steps` | `32` | NAR flow-matching midpoint steps |
| `--output-format` | `mp3` | Native 48 kHz stereo output. Choose `wav16`, `wav24` or `wav32` for PCM editing. |
| `--mp3-bitrate` | `320` | MP3 only. Choose 128, 192, 256 or 320 kbps. |
| Port | `127.0.0.1:18099` | Engine comes up on demand with `--keep-loaded` and stays for later takes |
| Model | `YuE2-3B-BF16.gguf` + `YuE2-Vae-F32.gguf` | Full-precision weights from `.dependency/yue2-studio/data/models/yue2-cpp/` |

## Agent workflow

1. **Collect inputs** — a `style` tag line and lyrics with section tags. When the lyrics live in a file the user points at, pass that path to `--lyrics` (the songs land beside it); otherwise pass the words themselves (literal `\n` between lines).
2. **Sanity check** — language first in `--style`, every section tagged, choruses written out, nothing but sung words in the lyrics, lyric language matches the style language.
3. **Generate** — run `generate` with the defaults (no `--seed`: every song gets a random seed from the engine); add `--variations 2` when the user wants a choice of takes of one song, or `--count N` when the user wants N different songs from the same style + lyrics.
4. **Report** — give the output directory, each audio file with its size and duration from the script output, its resolved seed, and whether `trackNN_<genre>.score.abc` was produced.
5. **Another take** — a different `-o` directory, or `--count N` for more random songs; pass `--seed <n>` (a seed from an earlier `report.json`) to reproduce one song, or a different `--style`/`--lyrics` for a different song.
6. **Missing install** — follow **Setup**, register `yue2-studio` in `manifest.json`, rerun `doctor`, retry the same command.

## Troubleshooting

| Issue | Fix |
|---|---|
| `Tool 'yue2-studio' not found` / not populated | Setup steps 2–5: extract the studio archive, download the weights, register `yue2-studio` in `.dependency/manifest.json` |
| `Missing backbone weights` / `Missing VAE weights` | Re-run Setup step 3; check file sizes |
| Engine exits at start, log says cuBLAS missing | Setup step 4 (NVIDIA cuBLAS DLLs beside `yue-server.exe`) |
| Runs on Vulkan instead of CUDA | The script starts the engine from `resources/yue2-cpp/cuda13/` (or `cuda12/` on older drivers) so ggml finds `ggml-cuda.dll`; without an NVIDIA driver it falls back to Vulkan |
| `yue-server exited with code …` | Read `.dependency/yue2-studio/run/yue-server.log`; usually a missing DLL or an unsupported GPU driver |
| Out of VRAM | Close other GPU apps (the studio window holds VRAM too); run one job at a time |
| `Output already holds MP3 or WAV tracks` | Pass a new `-o <dir>` |
| `Lyrics file not found` | Check the `.txt` / `.md` path passed to `--lyrics` |
| `Job … failed: prompt too long` | Shorten the lyrics or the style |
| Server on 18099, but another copy of the studio is open | Stop the studio, or the engine answers `doctor` and `generate` reuses it |
| No `score.abc` | The server returned no score; check the job did not run in `cot=off` |
| Song sounds like the previous take | That happens only when you pass the same `--seed <n>` with the same style + lyrics. Without `--seed` the engine draws a random seed each run; use `--count N` for several songs, or `--variations` for another acoustic rendering of one song |
| Several songs wanted | One `--count N` call: every song gets its own random seed and lands in the same output directory as `track00_pop.mp3` …; pass `--seed <n>` only to reproduce a specific song |
| Downloads slow | Replace `huggingface.co` with `hf-mirror.com` |

## Scope

- **Songs from style + lyrics** (vocals and accompaniment, up to the model's 6–10 minute limit). Not a prompt-only BGM/sound-effect generator: put the style in `--style` and the sung words in `--lyrics`.
- **No covers, no instrumental mode, no score editing** in this skill — see [reference.md](reference.md) for what the engine itself offers.
- **No mastering, trimming or format conversion**: use [audio-loudness-normalization](../audio-loudness-normalization/SKILL.md), [audio-to-ogg](../audio-to-ogg/SKILL.md), [audio-to-wav](../audio-to-wav/SKILL.md).

## Related

- Engine protocol, request fields, artifacts, license: [reference.md](reference.md)
- Copy-paste commands: [CLI.md](CLI.md)
- Upstream: [timoncool/YuE2-Studio](https://github.com/timoncool/YuE2-Studio) · [ServeurpersoCom/yue2.cpp](https://github.com/ServeurpersoCom/yue2.cpp) · [multimodal-art-projection/YuE](https://github.com/multimodal-art-projection/YuE) · weights [Serveurperso/YuE2-GGUF](https://huggingface.co/Serveurperso/YuE2-GGUF)
