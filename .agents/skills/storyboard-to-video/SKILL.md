---
name: storyboard-to-video
description: >-
  Turn a storyboard-lines YAML and one voice sample into a narrated MP4 with synchronized visuals and an original AI-generated score.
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
[voice clip](../ai-text-to-speech/SKILL.md) per ID from the same voice sample,
[trims](../audio-trim/SKILL.md) both ends, [pads](../audio-pad/SKILL.md) each
end by 0.25 s, then joins the clips in order. Check the narration for clipped
words and unnatural pauses. Keep `voice.wav` and `timeline.json` together.

For voice consistency, calm or zero-weight lines use plain voice cloning.
Other lines use 30% of the YAML weight for speech (maximum 0.30). Keep the
original weights in the timeline for visuals and music.

## Create the video

Do not draw playback progress bars anywhere in the video, including
decorative lines that fill as the video plays. Remove any such bars from
reused animations before rendering. Leave playback progress to the player.

Default to **4K UHD (3840 × 2160, 16:9) at 60 fps** for both the silent
render and the final MP4. Honor user-specified dimensions, aspect ratio and
frame rate. For vertical 9:16 video, default to 2160 × 3840 at 60 fps.

Render editable visuals, text and animation directly at the target resolution
and frame rate. Lower-resolution or lower-frame-rate previews are fine for
review. Render the final video from the sources instead of upscaling a preview
or duplicating frames. If the target is unattainable, explain the blocker and
ask before lowering the delivery quality.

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

## Score to picture

Design the visuals and original AI score together on the narration timeline.
Choose a few moments where sound can direct attention. Mark their absolute
times in the rendered picture and decide what the viewer should feel at each.
Listen to the actual delivery for pauses and stressed words.

Shape musical phrases around the movement and emotional arc of the scene.
A swell might follow a camera push, fall silent just before a reveal, then
resolve as the subject comes into view. A rhythmic accent can land on an
impact, while a sustained phrase can connect several cuts. Let quieter
moments breathe. Avoid accenting every cut or restarting music at each line.
Thin the arrangement under important words and let it open up in pauses.

Compose through `total_duration` so the ending lands with the final visual
gesture. Recheck musical cues against the rendered picture after timing edits.
Choose the generation method freely, including writing an original composition
and synthesizing it in code. Generate the sound from scratch. Do not search
for, import, sample or adapt existing music, loops, recordings or prior scores.
Use the voice reference only for speech.

Write the generated music as `score.wav` beside the current `timeline.json`.
Keep the generation source or prompt in the same run for review. If generation
fails, try another original synthesis method. Never substitute an existing
track or a preset fallback. Report any unresolved blocker before mixing.

## Finish and verify

Check the beginning, middle and end of the rendered video for embedded
playback progress bars. If one appears, remove it and render again.

Probe the silent MP4 before mixing and the final MP4 after mixing. Verify
that both match the target dimensions and frame rate. Report the measured
resolution and frame rate with the duration.

Run `finish` with the timeline and silent MP4. It checks video duration within
one frame, adds [background music](../video-bgm/SKILL.md), mixes `voice.wav`
and verifies the final streams. Watch and listen to the final mix at normal
speed. Check whether each chosen accent lands on the intended action, the
music supports emotional shifts and the narration stays clear. If a cue
feels early, late or distracting, adjust the score or edit, remix and review.
Return links to the final MP4, timeline, narration
and available editable sources. Report duration, how the score was generated and any
unverified steps.
