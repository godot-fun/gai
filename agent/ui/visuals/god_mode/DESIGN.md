# GOD MODE — port of `space/god-mode`

Source-level port of the WebGL piece `AIDIY/space/god-mode` (three.js + GPGPU particles) to a
Godot `VisualEffect`. The universe runs behind the agent: five procedural forms, a per-form
camera shot, a gravitational lens and a detonation, and **every tool call advances the swarm by
one form**.

The port keeps the original's shader math line for line — `shapes.glsl`, `particle.vert/frag`,
`backdropFrag`, `lensFrag`, the camera shots and the `Universe` state machine — and changes only
what an overlay on a live interface cannot do (see [Deviations](#deviations)).

## Files

| File | Source | Role |
|---|---|---|
| `gm_common.gdshaderinc` | `shaders/noise.glsl` | simplex noise, flow field, hashing, gaussian scatter |
| `gm_shapes.gdshaderinc` | `shaders/shapes.glsl` | the five forms, as `Shape` records generated from 8 seeds per particle |
| `gm_particle.gdshader` | `shaders/particle.vert.glsl`, `particle.frag.glsl` | the swarm: projection, morph, DOF/bokeh, diffraction spikes |
| `gm_motes.gdshader` | `gpu/DepthLayers.ts` (`Motes`) | foreground dust, always out of focus |
| `gm_backdrop.gdshader` | `postShaders.ts` (`backdropFrag`), `gpu/Backdrop.ts` | deep-space dust and the far star field |
| `gm_light.gdshader` | `gpu/PostFX.ts` (bloom, flare), `lensFrag` (photon ring) | additive light: bloom, photon ring, shockwave, anamorphic streak, grain |
| `gm_lens.gdshader` | `postShaders.ts` (`lensFrag`) | Einstein deflection, event-horizon shadow, pointer micro-lens |
| `GodModeUniverse.gd` | `app/Universe.ts` | morph state, collapse, blast, birth, heartbeat, **form queue** |
| `GodModeCamera.gd` | `app/CameraRig.ts` | the five shots, damped springs, dolly-zoom, crane, handheld, blast kick |
| `GodModeForms.gd` | `ui/UI.ts` form list | text-free five-form indicator |
| `GodMode.gd` | `app/App.ts` | layer stack, uniforms, agent-event wiring |

## The five forms

Same order, same procedural seeds, same colours as the original:

| # | Form | Shot (`CameraRig.ts`) |
|---|---|---|
| 0 | `GALAXY` | wide 3/4 hero, `fov 44`, subject pushed right (`shift_x 0.16`) |
| 1 | `BLACK_HOLE` | long lens (`fov 30`), near the disk plane, dead centre |
| 2 | `DNA` | close, dutch tilt (`roll 0.16`), the helix cuts the frame diagonally |
| 3 | `NEBULA` | wide-angle (`fov 58`) from inside the gas |
| 4 | `SINGULARITY` | symmetrical telephoto (`fov 34`) |

A morph is a per-particle staggered blend (`morph_progress`) plus the original's
`transition = sin(PI * mt)` turbulence, so the swarm ripples from one form into the next
instead of cutting.

## One tool call, one form — and never a jump

Tool events arrive in bursts: a tool that takes three seconds in a human run finishes in
milliseconds in a fast one. In the browser a form change is a key press, so a new morph may cut
the previous one in half; here that would make the swarm snap between shapes.

`GodModeUniverse.request_form_change()` therefore only *queues* a change. `update()` starts the
next morph only when `morph >= 1.0`, so:

* every tool call is one form change (the queue holds at most `MAX_QUEUED_FORMS`, a full cycle);
* a morph is always played to completion, so the swarm travels through every requested form;
* a burst of tools becomes a sequence of full morphs (a slow, legible flip-book) rather than a
  flicker.

A detonation is throttled the same way (`BLAST_MIN_SECONDS`): many tools finishing at once read
as one blast, not a strobe.

## Layers

| Order | Node | Shader | Blend | What it paints |
|---|---|---|---|---|
| 1 | `ColorRect` backdrop | `gm_backdrop.gdshader` | add | deep-space dust along the view ray, far stars |
| 2 | `MultiMeshInstance2D` swarm | `gm_particle.gdshader` | add | 65 536 stars, one draw call |
| 3 | `MultiMeshInstance2D` motes | `gm_motes.gdshader` | add | 48 out-of-focus dust specks |
| 4 | `ColorRect` light | `gm_light.gdshader` | add | bloom, photon ring, shockwave, flare, grain |
| 5 | `ColorRect` lens | `gm_lens.gdshader` | mix, masked | gravitational lens and event-horizon shadow |
| 6 | `Control` forms | `GodModeForms.gd` | — | five marks, no text |

Nothing is uploaded per particle: `INSTANCE_ID` is hashed into the eight seeds the forms
consume, and the vertex shader writes the quad position, size, colour and alpha. A frame costs
one instanced draw call for the swarm.

## Deviations

| Original | Port | Why |
|---|---|---|
| GPGPU ping-pong (`position.glsl`, `velocity.glsl`) integrating springs, vortex, blast | the same motion in closed form per vertex: blended target, flow turbulence, collapse pull, blast impulse | a 2D canvas has no persistent compute texture; closed form keeps every particle on the GPU and one draw call |
| UnrealBloom + anamorphic blur chain | bright-pass over the backbuffer's mip chain in `gm_light` | no render-target chain in a 2D overlay; the mip taps bloom the star field just as well |
| Final ACES grade, vignette, grain over the whole frame | additive bloom/flare/grain; no global grade | an agent overlay may add light but must not tint or darken the interface behind it |
| Letterbox bars (2.39:1) | none | requested |
| Title, telemetry, hint, chapter cards, reticle, form labels | none | requested |
| Synthesized WebAudio score | none | requested |
| Mouse / keyboard / hand gestures, autopilot | tool calls and the agent stream drive the film | it is a background for an agent run |
| 262 144 particles (ULTRA) | 65 536 (mobile: 20 000) | the same perceived density at app resolutions |

## Direction

`GodModeUniverse` owns time: `on_agent_start` plays the big bang (`rebirth`), the stream raises
energy and spin, each tool start queues a form change, each tool end may detonate, and
`on_agent_end` collapses everything into the horizon for `END_SECONDS` before the overlay fades.
A quiet app cools the field back to its baseline heat.
