---
name: storyboard-to-video
description: >-
  Turn a storyboard-lines YAML and one voice sample into a narrated MP4 with visuals and music tailored to the dialogue.
  Use to convert storyboards into videos, add voice-overs to scripted dialogue, or time visuals to match narration.
---

# Storyboard to video

Use one [storyboard-lines](../storyboard-lines/SKILL.md) YAML and a clear spoken
voice sample per language. Follow [repository rules](../AGENTS.md) and the
[CLI](CLI.md). Carry the project through all three stages.

## Prepare the narration

Run `prepare`. The project folder sits beside the YAML and uses its filename
without the extension. If nonempty, a new run goes under `run-2`, `run-3`, etc.
Use the printed timeline's parent for all generated assets, editable sources,
renders, music and mixes. Leave input files in place.

The script validates the YAML, generates one
[voice clip](../ai-text-to-speech/SKILL.md) per ID using its emotion and weight,
[trims](../audio-trim/SKILL.md) both ends, [pads](../audio-pad/SKILL.md) each
end by 0.25 s, then joins the clips in order. Check the narration for clipped
words and unnatural pauses. Keep `voice.wav` and `timeline.json` together.

## Create the video

Read the complete timeline and listen to the narration. Honor the user's
creative direction. Decide the visual style, assets, shot structure, camera
movement, transitions, captions, tools and rendering method based on the
story, audience and available resources. Create and review the actual visuals.

Use `shots` as dialogue cues in seconds. A line may span several cuts, and one
continuous shot can cover several lines. Synchronize key events with the
spoken ideas. Each `[start, end)` includes padding. `speech_start` and
`speech_end` exclude that padding and provide approximate speech boundaries
without word-level alignment.

Deliver a silent MP4 with no audio stream matching `total_duration`, including
any titles and credits. If necessary, use [video-remove-audio](../video-remove-audio/SKILL.md).
Fix timing in the visuals and preserve the narration.

Use the user's requested music when supplied. Otherwise select or create music
that suits the emotion and pacing, leaving room for speech. Pass the chosen
track or playlist directory to `finish --bgm`. Use the built-in chord loop only
when no suitable music is available. Keep the voice reference out of the score.

## Finish and verify

Run `finish` with the timeline and silent MP4. It checks video duration within
one frame, adds [background music](../video-bgm/SKILL.md), mixes `voice.wav`
and verifies the final streams. Review the opening, key cues and ending for
sync and voice clarity. Return links to the final MP4, timeline, narration
and available editable sources. Report duration, music choice and any
unverified steps.
