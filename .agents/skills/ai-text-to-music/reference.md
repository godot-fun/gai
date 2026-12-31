# ai-text-to-music — reference

What runs under the hood, what the artifacts mean, and the engine's own protocol for anyone extending the skill.

## Pipeline

```text
style tags + lyrics
        ↓  AR (LM half of the Qwen3 backbone)   → ABC score, then semantic codes (25 per second, one per 40 ms frame)
        ↓  NAR (same backbone, flow matching)   → acoustic latents (64 channels per frame, 32 midpoint steps)
        ↓  VAE (Oobleck decoder)                → 48 kHz stereo audio
```

- `cot=full` asks for a chord-annotated ABC score first (the editable "white box"); the score comes back in the reply.
- `cot=melody` plans only the melody; `cot=off` skips the symbolic stage.
- Engine = `yue-server.exe` from **YuE2 Studio** (Ultimate Music Studio, [timoncool/YuE2-Studio](https://github.com/timoncool/YuE2-Studio), MIT), which bundles [ServeurpersoCom/yue2.cpp](https://github.com/ServeurpersoCom/yue2.cpp) (MIT) with all ggml backends (CUDA 12, CUDA 13, Vulkan, CPU variants).

## Installed layout

```text
.dependency/yue2-studio/
├─ YuE2-Studio.exe
├─ resources/yue2-cpp/             yue-server.exe, ggml*.dll, cuda12/·cuda13/ggml-cuda.dll, VC runtime, cublas*_13.dll
├─ data/models/yue2-cpp/           YuE2-3B-BF16.gguf, YuE2-Vae-F32.gguf
└─ run/                            yue-server.pid, yue-server.log (written by the skill)
```

Manifest entry used by the script:

```json
"yue2-studio": {
  "populated": true,
  "bin": ".dependency/yue2-studio/resources/yue2-cpp/yue-server.exe",
  "model": ".dependency/yue2-studio/data/models/yue2-cpp"
}
```

## Engine command line (started by the script)

```text
yue-server.exe --model <model>/YuE2-3B-BF16.gguf --vae <model>/YuE2-Vae-F32.gguf --host 127.0.0.1 --port 18099 --keep-loaded
```

Working directory: `resources/yue2-cpp/cuda13/` (or `cuda12/`). ggml's backend loader scans the executable directory and the working directory, so running from the CUDA folder loads `ggml-cuda.dll` and selects CUDA0; without an NVIDIA driver the engine falls back to Vulkan. Environment `GGML_BACKEND_PATH` can also point at the DLL.

Other engine flags (not exposed by the skill): `--device CUDA0|Vulkan0|CPU`, `--adapters <dir>` (LoRA directory), `--transcriber <gguf>` (SheetSage2, enables `/transcribe` for covers), `--max-batch <N>` (KV sets per batch, default 1), `--max-seq <N>` (KV cache size), `--kv-q8` (Q8_0 KV cache), `--no-fa`, `--clamp-fp16`.

## Request the skill sends (`POST /synth`)

```json
{
  "style": "<--style verbatim>",
  "lyrics": "<--lyrics with real newlines>",
  "cot": "full",
  "lm_seed": -1,
  "seed": -1,
  "lm_batch_size": 1,
  "synth_batch_size": 1,
  "steps": 32,
  "output_format": "mp3",
  "mp3_bitrate": 320
}
```

- **`lm_seed`** — AR stage: decides the ABC score, the semantic codes and the song length (`-1` = random).
- **`seed`** — NAR stage: initial Gaussian noise of flow matching; same score and codes, another acoustic rendering (`-1` = random).
- `-1` is also the server default: `GET /props` reports `defaults.lm_seed` and `defaults.seed` as `-1`, so the engine draws a random 64-bit seed per request and returns the resolved values in each track's replay JSON (verified: a request with `-1/-1` came back with resolved `lm_seed` / `seed`). The skill's default `--seed` is `-1`, so every song of a `--count N` run gets its own random seed; an explicit `--seed N` sends `N + i` per song.
- Batch rules: within one request, song `i` uses `lm_seed + i`; variation `j` uses `seed + j` (applied to the resolved random base too).
- Full field list of the engine's `Yue2Request` (all optional, defaults in the server): `style`, `lyrics`, `abc`, `cot`, `duration` (360.0 s), `lm_seed`, `seed`, `steps` (32), `lm_batch_size` (1), `synth_batch_size` (1, max 9), `cfg_scale` (-1 = protocol: 1.01 for `off`, else 1.0), `semantic_tokens`, `peak_clip` (10), `output_format` (`mp3` | `wav16` | `wav24` | `wav32`), `mp3_bitrate` (128), `source_tokens`, `source_start`, `source_end`, `adapters`, `abc_sampling`, `semantic_sampling`.
- Steps 16 is about 35 % faster for NAR+VAE with ~0.2 dB spectral difference; 8 and 4 step further.

## HTTP endpoints (yue2.cpp)

| Endpoint | Use |
|---|---|
| `POST /synth` | Submit a `Yue2Request`, returns `{"id": "..."}` |
| `GET /job?id=N` | Poll: `running` / `done` / `failed` / `cancelled` (plus `error`) |
| `GET /job?id=N&result=1` | `multipart/mixed` (`yue2-batch-boundary`): per track, song-major — JSON replay request (carries `abc`, `semantic_tokens`, resolved seeds), audio, raw f32 `[T, 64]` latents |
| `POST /job?id=N&cancel=1` | Cancel a job |
| `GET /health`, `GET /props`, `GET /logs` | Status, defaults, SSE log |
| `POST /transcribe`, `POST /tokenize`, `POST /vae` | SheetSage2 transcription, audio tokenizer codes, VAE encode/decode (need the extra GGUFs / a `--tokenizer`) |

One worker thread runs jobs FIFO, so submit several jobs to make several different songs without raising `--max-batch` — that is what `--count N` does: one job per song, each with its own seed (`-1` → the engine draws a random one per job; `--seed N` → `N + i`). Every job writes into the same `-o` directory; the `trackNN` index keeps counting across songs and variations.

## Outputs (`-o` directory)

All files of one `generate` call — every song and every variation — land directly in the `-o` directory, numbered `track00_<genre>`, `track01_<genre>`, … in song-major order. `-o` defaults to `<lyrics-file-dir>/ai-text-to-music/` when `--lyrics` is a file, else `<current-dir>/ai-text-to-music/`.

| File | Content |
|---|---|
| `trackNN_<genre>.mp3` | 48 kHz stereo MP3 at 320 kbps by default, or `trackNN_<genre>.wav` for WAV formats (one per track, song-major) |
| `trackNN_<genre>.score.abc` | ABC score composed in `cot=full` (Vocal + Ins voices, chord symbols) — absent when the server returned no score |
| `trackNN_<genre>.replay.json` | Replay request: `abc`, `semantic_tokens`, resolved seeds. Feeding `semantic_tokens` back skips the AR stage (cheap re-render); editing `abc` re-renders the edited composition |
| `trackNN_<genre>.latent.f32` | Raw f32 `[T, 64]` VAE latents the audio was decoded from |
| `report.json` | Per song: job id, elapsed seconds, the request sent, per-track audio seconds / seeds / files; plus sha256 of every output file |

## Weights sources

| File | Source | Size |
|---|---|---|
| `YuE2-3B-BF16.gguf` | `Serveurperso/YuE2-GGUF@e630f2b` | 7.17 GB (full precision, installed) |
| `YuE2-Vae-F32.gguf` | same | 530 MB (installed) |
| `SheetSage2-*.gguf` + `MERT-v2-FullSong-*.gguf` | same (covers only) | 101–218 MB + 860 MB–2.36 GB |
| `nar_lora_joint_v9.safetensors` | `Mothersuperior/yue2-mothersuperior-realaudio-tokenizer-v4@e2e63d8` | 134 MB |

The Hugging Face repository also publishes smaller quantized backbones (Q8_0, Q6_K, Q5_K_M); this skill installs and uses only the BF16 reference weights.

## Limits and caveats

- **English and Mandarin vocals** are the supported languages; match the lyric language to the `style` language.
- 25 frames per second, 6–10 minute ceiling; the engine's semantic stage is capped (9000 codes ≈ 360 s).
- Same seeds do not guarantee byte-identical audio across engines, backends or versions; within one install and setting they reproduce.
- The engine loads the BF16 weights at first use and keeps them resident with `--keep-loaded` (studio log measured ~15.7 GB of a 24 GB card with the KV cache; dropping `--keep-loaded` frees the weights between stages).
- This skill does not cover: covers (`/transcribe` + `abc`), instrumental mode, LoRA adapters, score editing (those exist in the engine and the studio).

## License

- YuE2 model weights and the GGUF quants: **CC BY-NC 4.0** (non-commercial; companies need separate permission). Credit `#YuE2` when sharing generated work.
- YuE2 Studio code, yue2.cpp and this skill: MIT / Apache 2.0 as stated by their repositories.
