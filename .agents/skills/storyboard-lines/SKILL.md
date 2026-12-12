---
name: storyboard-lines
description: >-
  Splits dialogue into numbered storyboard lines with IndexTTS2 emotions, one YAML file per language.
  Use for multilingual dialogue, narration or voice-over lines and aligned storyboard
  shots per language.
---

# Dialogue to storyboard lines

- Use requested languages, otherwise supplied parallel versions or Chinese and
  English by default. Translate only missing versions. Preserve wording and order.
- Split at speaker, meaning or emotion changes. Keep sentences intact. Include
  only spoken words in the text. Omit timing, visuals and stage directions.
- Create one UTF-8 `Storyboard_<Language>.yaml` per language using capitalized
  English language names. Use the requested folder, otherwise the source folder
  or workspace for pasted lines. Preserve inputs. If replacement was not requested
  and outputs exist, put the set in a new numbered subfolder.
- For a video project, keep the set in a `storyboard/` folder so later steps
  read one place. Voice-over and video rendering are separate, external steps;
  the lines carry only the spoken text, emotion and weight.

## Format

Write a YAML list directly. Align all files by copying the same metadata
and translating only `text`.

- `id` is an integer starting at 1, consecutive without leading zeros.
- Choose one `emotion` from context. Use `happy`, `angry`, `sad`, `afraid`,
  `disgusted`, `melancholic`, `surprised` or `calm`. Use `calm` for neutral narration.
- Set numeric `weight` from 0 to 1 for intensity. Use 0.6 if unspecified.
  Readers also default to 0.6 when omitted.
- Write nonempty `text` as a quoted string or a literal block (`|-`) for
  multiple lines. Put one sentence on each line.

### Storyboard_Chinese.yaml

```yaml
- id: 1
  emotion: afraid
  weight: 0.7
  text: "你听见了吗？"

- id: 2
  emotion: calm
  weight: 0.6
  text: "是门后的小猫。"
```

### Storyboard_English.yaml

```yaml
- id: 1
  emotion: afraid
  weight: 0.7
  text: "Did you hear that?"

- id: 2
  emotion: calm
  weight: 0.6
  text: "It's the kitten behind the door."
```

## Validate before delivery

After writing the files, run [validate_storyboard.py](scripts/validate_storyboard.py)
once with **all expected paths**, including every requested language, as shown
in [CLI.md](CLI.md). Fix generated files and rerun until exit code 0.
If blocked, report the error instead of claiming validation passed.
Review the dialogue against the input for omissions, repetition and translation
accuracy. Return file links, shot count and validation result.
