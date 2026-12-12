---
name: audio-pad
description: Adds silence before and/or after a single audio file using FFmpeg. Use when the user wants audio padding, add silence at start/end, lead-in or tail-out, pre-roll/post-roll, spacing between clips, or extending a short SFX or voice line.
---

# Audio Pad

Add **digital silence** to the start and/or end of a clip, extending its duration. The inverse of `audio-trim`.

## Rules

When this skill applies, read and follow [AGENTS.md](../AGENTS.md) — run scripts as documented, install missing tools into `.dependency/`.

## Quick Start

Default: **0.5 s** silence on both sides, output to `<audio-dir>/audio-pad/<audio-name>`:

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio path/to/audio.wav
```

Both sides at the same custom length:

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio audio/sfx.wav -p 0.2
```

Per-side lengths (`0` disables that side):

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio audio/voice.wav -pi 0.1 -po 0.4
```

## Duration Guidelines

| Asset | Lead-in | Tail |
|-------|---------|------|
| UI clicks / ticks | 0.02–0.05 s | 0.02–0.05 s |
| Impacts / weapons | 0.02–0.08 s | 0.05–0.15 s |
| Voice lines | 0.1–0.3 s | 0.2–0.5 s |
| One-shot BGM / stingers | 0.3–1.0 s | 0.5–2.0 s |

Padding never needs to be shorter than the clip — values are free to exceed the source duration.

## Common Flags

`--audio` · `-p` / `--pad` · `-pi` / `--pad-in` · `-po` / `--pad-out` · `-o` / `--output`

```bash
.dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio audio/sfx.wav -p 0.2
```

Originals are never modified. Input must be a single audio file (`--audio`), not a directory. Supported: `.wav`, `.mp3`, `.ogg`, `.flac`, `.aac`, `.m4a`, `.wma`.

> **One rule for disabling a side: pass `0`.** `-pi 0` keeps the head tight, `-po 0` keeps the tail tight; both `0` is an error.

`-p/--pad` is a shortcut that overrides both `-pi` and `-po`. Padding uses FFmpeg `adelay` (leading, `all=1` covers every channel) and `apad=pad_dur` (trailing), so sample rate, channel layout and bit depth are preserved.

## Scope

- **Pad** inserts silence and changes duration.
- **Trim** removes existing silence or crops boundaries; use the `audio-trim` skill.
- **Fade** shapes volume at the boundaries without changing duration; use the `audio-fade` skill.
- Mixed-in background noise or room tone is not produced here — this writes pure digital silence.

## Agent Notes

1. Use the bundled script, not hand-written `adelay` / `apad` / `anullsrc`+`concat` graphs. Run every step through its script — the pipeline nests outputs under each skill folder.
2. **Looping BGM** — do not pad the tail (`-po 0`); inserted silence breaks the loop seam.
3. Duration is **millisecond** precision; values are rounded to the nearest ms (a tiny lead-in never rounds to zero).
4. Multi-step chains re-encode each time; convert to WAV first (`audio-to-wav`) for lossless intermediates.
5. Prefix calls in game engines usually want `-pi` only, so the tail stays sample-accurate with the original asset.

## CLI

Copy-paste commands: [CLI.md](CLI.md)

Filter details and pitfalls: [reference.md](reference.md)
