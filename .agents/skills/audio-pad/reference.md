# audio-pad reference

How the bundled script builds its FFmpeg command, and why.

## Filter chain

| Side | Filter | Notes |
|------|--------|-------|
| Leading | `adelay=delays=<ms>:all=1` | `all=1` applies the delay to every channel, so the script never counts channels. |
| Trailing | `apad=pad_dur=<seconds>` | `pad_dur` is the amount to append. `whole_dur` means the final total length and would shrink long clips. |

Both sides:

```
adelay=delays=500:all=1,apad=pad_dur=0.500000
```

Verified on a 6.720 s stereo 48 kHz WAV: `+0.5 s` both sides → `7.720 s`; a single side adds exactly its own duration.

## Why not the alternatives

- `anullsrc` + `concat` — has to match sample rate, channel layout and bit depth by hand; any mismatch errors out or silently resamples.
- `-ss` / `-to` / `-itsoffset` — input or muxer level tricks that do not reliably prepend audio to every container.
- `silenceremove` — removes silence, which is `audio-trim`, the opposite operation.

## Pitfalls

1. **`apad` needs a bound.** Without `pad_dur` (or `whole_dur`) the filter pads forever and the encode never finishes. The script always passes `pad_dur`.
2. **Millisecond rounding.** `adelay` takes integer milliseconds; `0.1234 s` becomes `123 ms`. A tiny non-zero lead-in is clamped to `1 ms` so it never disappears.
3. **`all=1` needs FFmpeg ≥ 4.2.** The bundled build (9.x) supports it. An older build needs `delays=<ms>|<ms>|...` repeated per channel.
4. **Loops.** Tail silence becomes part of the loop; pad only the head, or not at all.
5. **Codec churn.** Output keeps the input container and codec, so `.mp3` / `.m4a` are re-encoded and the pads stay true digital silence. WAV intermediates avoid generation loss across a longer pipeline.
6. **Video containers are rejected.** The input must be an audio file; extract audio first with `video-to-wav`.
