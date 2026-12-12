---
name: storyboard-to-video
description: >-
  Synthesizes per-shot Chinese or English voice-over from a YAML storyboard using IndexTTS2.
  Use for batch storyboard TTS, WAV files, speech timelines and SRT subtitles.
---

# Storyboard to Video

## Input

Use one [storyboard](../storyboard/SKILL.md) YAML file and one reference
voice per run. The filename selects the language. Supported inputs are
`Storyboard_Chinese.yaml` and `Storyboard_English.yaml`. Preserve the source.
If a reference voice is missing, ask which recording to use.

Each shot contains a consecutive integer `id` starting at 1, nonempty `text`,
an IndexTTS2 `emotion` and optional `weight` from 0 to 1 (default 0.6).
The script maps the label to a one-hot vector in this order:

`happy, angry, sad, afraid, disgusted, melancholic, surprised, calm`

## Run

Use the [IndexTTS environment](../ai-text-to-speech/SKILL.md) with PyYAML.
See [CLI.md](CLI.md) for commands. Run `synthesize.py` once per file so
the model loads once for all shots. Use `--report` for normal delivery.

- `--storyboard` and `--voice` are required. Set `--audio-dir` to override
  the default output root `<storyboard-directory>/<voice-stem>/`.
- Use the YAML emotion and weight unless the user requests an override.
  One explicit emotion source (vector, audio or text) replaces the label.
  `--emotion-weight` overrides the weight for every shot.
- `--limit 1` processes one pending shot. Existing WAVs are skipped unless
  `--force` is used. Regenerate affected audio after editing text or emotion.
- Padding targets 0.4 s of silence at each edge, including on existing WAVs.
  Use `--pad-duration` to adjust or `--no-pad` to disable.
- For subtitles alone, run `write_subtitles.py` on existing audio.

## Output

- `<Language>/01.wav`, `02.wav`, etc. contain the spoken text.
- `--report` writes `speech-timeline_<Language>.md` and `<Language>.srt`.
  Use `--no-subtitles` for the timeline alone. Subtitle times follow WAV
  durations with sentence cues weighted by character count.
- Report the output paths, completed shot count and any failures.
  Use [storyboard-av-mix](../storyboard-av-mix/SKILL.md) for video muxing.
