# GALAXY — port of `space/god-mode`

Source-level port of the WebGL piece `AIDIY/space/god-mode` (three.js + GPGPU particles) to a
Godot `VisualEffect`. The universe runs behind the agent: nineteen procedural forms, a per-form
camera shot, a gravitational lens and a detonation, and **every tool call advances the swarm by
one form**.

The port keeps the original's shader math line for line — `shapes.glsl`, `particle.vert/frag`,
`backdropFrag`, `lensFrag`, the camera shots and the `Universe` state machine — and changes only
what an overlay on a live interface cannot do (see [Deviations](#deviations)).

## Files

| File | Source | Role |
|---|---|---|
| `galaxy_common.gdshaderinc` | `shaders/noise.glsl` | simplex noise, flow field, hashing, gaussian scatter |
| `galaxy_shapes.gdshaderinc` | `shaders/shapes.glsl` | the nineteen forms, as `Shape` records generated from 8 seeds per particle |
| `galaxy_particle_body.gdshaderinc` | `shaders/particle.vert.glsl`, `particle.frag.glsl` | the swarm: projection, morph, DOF/bokeh, diffraction spikes |
| `galaxy_particle.gdshader` / `_ink` | — | the two wrappers of that body: `blend_add` (dark) and `blend_mix` (light) |
| `galaxy_motes_body.gdshaderinc` | `gpu/DepthLayers.ts` (`Motes`) | foreground dust, always out of focus |
| `galaxy_motes.gdshader` / `_ink` | — | the two wrappers of the mote body |
| `galaxy_backdrop_body.gdshaderinc` | `postShaders.ts` (`backdropFrag`), `gpu/Backdrop.ts` | deep-space dust and the far star field |
| `galaxy_backdrop.gdshader` / `_ink` | — | the two wrappers of the sky body |
| `galaxy_light.gdshader` | `gpu/PostFX.ts` (bloom, flare), `lensFrag` (photon ring) | additive light: bloom, photon ring, shockwave, anamorphic streak, grain |
| `galaxy_light_ink.gdshader` | the same passes, kept as shapes | light-theme ink: photon ring, shockwave, streak, hot core; **no bloom** |
| `galaxy_lens.gdshader` | `postShaders.ts` (`lensFrag`) | Einstein deflection, event-horizon shadow, pointer micro-lens |
| `GalaxyUniverse.gd` | `app/Universe.ts` | morph state, collapse, blast, birth, heartbeat, **form queue** |
| `GalaxyCamera.gd` | `app/CameraRig.ts` | one shot per form, damped springs, dolly-zoom, crane, handheld, blast kick |
| `GalaxyForms.gd` | `ui/UI.ts` form list | text-free form indicator, one mark per form |
| `Galaxy.gd` | `app/App.ts` | layer stack, uniforms, agent-event wiring |

## Light theme

Additive light is invisible on white chat — adding light to white leaves white, which is why the
effect reads as "nothing at all" on a light page. Every additive layer therefore has an `_ink`
twin that compiles the **same body** and differs only in `render_mode` and the `GALAXY_INK`
define:

| Layer | Dark | Light |
|---|---|---|
| backdrop | `galaxy_backdrop.gdshader` (`blend_add`) | `galaxy_backdrop_ink.gdshader` (`blend_mix`) |
| swarm | `galaxy_particle.gdshader` (`blend_add`) | `galaxy_particle_ink.gdshader` (`blend_mix`) |
| motes | `galaxy_motes.gdshader` (`blend_add`) | `galaxy_motes_ink.gdshader` (`blend_mix`) |
| cinema light | `galaxy_light.gdshader` (`blend_add`) | `galaxy_light_ink.gdshader` (`blend_mix`) |
| lens | `galaxy_lens.gdshader` (`mix`, masked) | unchanged |

What changes under `GALAXY_INK`:

* **Brightness becomes coverage.** The additive pass writes `COLOR.a = 1` and sums light; the ink
  pass spends that sum as alpha, so the composition — every form, every morph, every blast — is
  unchanged and only the medium differs (`alpha ≈ luminance × vertex alpha × gain`). The two gains
  live beside their bodies (`GALAXY_INK_GAIN`): the swarm is authored at a visible ~0.19, the motes
  at a nearly invisible ~0.03, so each needs its own multiplier.
* **The palette is ink, not neon.** `galaxy_ink_tint` in `galaxy_common.gdshaderinc` keeps the hue
  of a star and drops its value into the 0.06–0.42 band; a near-white star loses its chroma and
  falls back to slate, otherwise the white-hot cores of a collapse read as saturated green-blue.
  Every form keeps the colour it was authored with, so `COMET` stays teal and `UMBRA` stays warm.
* **The sky loses its dust.** A dark gradient wash over white chat reads as a dirty screen, so the
  sky keeps only the far star field, as faint specks (`alpha ≤ 0.28`).
* **The cinema light drops the bloom.** A bloom taken off a white frame only smears it grey; the
  ring, the shockwave and the streak survive as ink, and the light pass no longer samples the
  screen at all.
* **The form marks follow.** `GalaxyForms.apply_theme` swaps the warm tick for the same ink band.

`Galaxy.apply_theme` swaps the shaders on the existing materials on `AgentEvents.events.theme_changed`, so
the multimeshes are never rebuilt and a theme switch costs one shader bind per layer.

## The forms

Ids 0–4 are the original forms: same order, same procedural seeds, same colours. Ids 5–18 extend
the set with the same rules (one function per form, seeds in, nothing stored), because the form id
is the shader id and appending cannot disturb the source forms.

| # | Form | Shot | Family |
|---|---|---|---|
| 0 | `GALAXY` | wide 3/4 hero, `fov 44`, subject pushed right (`shift_x 0.16`) | diffuse, tilted disc |
| 1 | `BLACK_HOLE` | long lens (`fov 30`), near the disk plane, dead centre | dense centre, thin disc |
| 2 | `DNA` | close, dutch tilt (`roll 0.16`), the helix cuts the frame diagonally | sparse strands, vertical |
| 3 | `NEBULA` | wide-angle (`fov 58`) from inside the gas | diffuse, no centre |
| 4 | `SINGULARITY` | symmetrical telephoto (`fov 34`) | radial, symmetric |
| 5 | `PULSAR` | close (`fov 36`), off the spin axis so both beams cross the frame | sparse, twin beams |
| 6 | `RINGS` | 3/4 just above the ring plane (`el 0.3`, `fov 40`) | compact, hard-edged |
| 7 | `WORMHOLE` | dead on the axis (`fov 46`), straight down the throat | deep, perspective |
| 8 | `SUPERNOVA` | 3/4 off-axis, close (`dist 0.84`, `fov 40`) | hollow shell |
| 9 | `GLOBULAR_CLUSTER` | the tightest lens (`fov 30`), dead centre | dense ball, no plane |
| 10 | `COSMIC_WEB` | the widest lens (`fov 52`), from above the web's plane | filaments, no centre |
| 11 | `COMET` | near the orbital plane (`roll 0.06`, `fov 42`), nucleus left of centre | asymmetric head + two tails |
| 12 | `GALAXY_MERGER` | 3/4 from above (`el 0.32`, `fov 46`), the pair on the diagonal | two centres |
| 13 | `STELLAR_STREAM` | wide and rolled (`roll -0.16`, `fov 50`), the ribbon crosses the frame | one long band |
| 14 | `HOURGLASS` | 3/4 above the waist (`fov 44`), both lobes open across the frame | pinched waist, two lobes |
| 15 | `CORONA` | low over the limb, close (`dist 0.84`, `fov 40`) | one solid disc, many arcs |
| 16 | `UMBRA` | flat on the sheet, wide and rolled (`roll 0.1`, `fov 48`) | a sheet with a rift in it |
| 17 | `GAI` | dead centre, square on, close (`dist 0.6`, `fov 40`) | flat graphic: the brand mark |
| 18 | `GAI_NAME` | centred, and close enough that the word spans the frame (`dist 0.4`, `fov 40`) | flat graphic: the app name |

### Order

`advance_form()` walks `FORM_ORDER`, not the id order:

```
GALAXY → COMET → UMBRA → BLACK_HOLE → DNA → PULSAR → NEBULA → HOURGLASS
       → RINGS → CORONA → WORMHOLE → SUPERNOVA → GLOBULAR_CLUSTER
       → COSMIC_WEB → GALAXY_MERGER → STELLAR_STREAM → GAI → GAI_NAME → SINGULARITY → (GALAXY)
```

Neighbouring forms always differ in silhouette, density *and* topology, so no morph blends a
diffuse form into another diffuse form (which reads as a slow reshuffle rather than a change).
The extensions were placed to break the two weak pairs the source order had
(`DNA → NEBULA`, `NEBULA → SINGULARITY`) and to close the loop on a filled core: a run's finale
collapses into the horizon, which reads better from `SINGULARITY` than from a wide web.

`UMBRA` sits second because it is the only form whose subject is the *absence* of light:
after the comet's hard bright head, a sheet with a canyon carved out of it is the largest contrast
the set can open with. `HOURGLASS` follows `NEBULA` (diffuse, no axis → one sharp axis) and
`CORONA` follows `RINGS` (flat, dim, wide → a small solid disc with arcs standing off
it), each pair changing topology rather than texture.

`GAI` closes the cycle: the brand mark lands after the long ribbon, then rearranges into `GAI_NAME`
— the mark and the word are the same letterforms, so the morph between them reads as a logo
animating into its name — and the run then collapses out of the word into the horizon. Both are
shot square on and still; every other form is three-dimensional and moving, so a flat, centred,
motionless graphic reads as a title card.

The back half is a life cycle — `SUPERNOVA` (hollow shell) → `GLOBULAR_CLUSTER` (dense ball) →
`COSMIC_WEB` (filaments between nodes) → `GALAXY_MERGER` (two discs) → `STELLAR_STREAM` (one
ribbon) — every step changing topology, not just texture. `COMET` sits right after `GALAXY`
because it is the only asymmetric form: a run always starts with the widest contrast available.

### Adding a form

Four places, all additive:

1. `galaxy_shapes.gdshaderinc` — one `vec4 a, vec4 b → Shape` function plus an `if (id == N)` branch
   in `get_shape()`. Keep the target inside the ~3.9 × 4.6 world frame. Radius/angle must come
   from `seed_mix(a, b)`, not from one seed lane: a lane holds only 256 values, so a radial
   structure built on one lane renders as a handful of dotted circles (moiré), not a sheet.
2. `GalaxyUniverse` — append to `enum Form`, bump `FORM_COUNT`, slot it into `FORM_ORDER`.
   `MAX_QUEUED_FORMS` stays at 5: eight queued morphs is already ten-plus seconds of backlog.
3. `GalaxyCamera.SHOTS` — one shot per form (`dist`, `az`, `el`, `roll`, `fov`, `shift_x`,
   `shift_y`). A form without its own lens reads as the previous form re-skinned.
4. `agent/test/visual/unit/GalaxyTest.gd` — the form names, count and shots are asserted.

Cost: the swarm still evaluates only the two forms currently blending, so per-particle work does
not grow with the number of forms. What grows is the compiled shader (`get_shape` becomes a longer
branch chain) — compile time and register pressure, not frame time.

Measured at 14 forms on a 4090 at 1280×720 (OpenGL compatibility): effect construction 0 ms,
`add_child` 49 ms (the two multi-meshes), first frame 60 ms, first *draw* 14 ms with a warm driver
shader cache, 4 ms on the second draw. The one-off cost is the cold shader pipeline compile, which
took ~2.7 s the very first time these shaders were seen on this machine; warm starts are ~15 ms.
That is a start-up cost, not a per-frame one — but it is the number to watch, and the reason to
split the library across two shader variants (or move to a `uForms[N]` / `uWeights[N]` weight
array, as `chrome_blob` and `stellar_field` already do) before adding many more forms — at
seventeen the branch chain is still cheap, at thirty it is not.

Two more rules learned while adding 14–16:

* A form whose interest is a *volume* has to be a shell, not a filled ball. `CORONA` first
drew its star as `r = R0 * sqrt(seed)`; projected that is a sparse dot cloud, and the fix was a
thin shell (`r = R0 * (0.9 + 0.1 * seed)`), which projects to a solid, limb-brightened disc.
* A form whose interest is a *silhouette* cannot rely on the swarm's own colour alone: `UMBRA`
carves its rift by leaving particles out and spends its brightness on the two banks either side,
because additive light has no way to darken anything.
* `GAI_NAME` needed one more piece of machinery: a word is three letters wide, so a portrait
window cannot hold it. The effect measures the frame and passes `uGaiFit` (how much of the word's
width survives), and the shape scales its own layout by it — the letters shrink, the swarm does
not lose density, and nothing is ever clipped. Same pattern as `uDnaTilt`: a form that cares about
the frame gets one uniform, not a special case in the camera.
* `GAI` is the same trick applied to a logo. Additive light cannot draw the mark's black lettering,
so the letters are left empty and a rim is lit along their edge (a signed distance to the ink
blocks, `gai_ink_sd`): the stencil reads as ink without ever drawing black. The block coordinates
are the icon's own `icon.svg` units (1280 × 1280, y down), so the shape is the brand's, not an
approximation of it — never redraw a logo by eye when the source geometry is in the repo.

One more rule learned the hard way: put per-form motion in `galaxy_shapes.gdshaderinc` itself rather
than in a new global uniform when only one form needs it. `SUPERNOVA` reads `uShellKick`, which
`Galaxy` feeds from `universe.shock_amp`, so its ejecta keep travelling outward for a moment
after a detonation while every other form freezes with the frame.

A morph is a per-particle staggered blend (`morph_progress`) plus the original's
`transition = sin(PI * mt)` turbulence, so the swarm ripples from one form into the next
instead of cutting.

### Nothing switches on or off, it only fades

The brightest thing on screen is the diffraction-spiked stars, so every term that decides whether
a star is spiked has to be continuous. Three things used to break that, and each one read as a
bright star blinking:

* `step()` on the focus disc (`1.0 - smoothstep(1.0, 4.0, coc)`) — a star passing through focus
  mid-morph crossed the threshold in one frame;
* `total = max(total, 26 px)` with `alpha *= 5` — a binary jump in sprite size and energy;
* `uSpikes` multiplied by `recover`, which `detonate()` resets to zero, so every tool call
  switched the whole population off for a few frames.

Fixed by: `star_rank` is a constant of the particle (a narrow `smoothstep` only softens the edge of
the population), the focus gate opens over `coc` 1.5–8 px, `GalaxyUniverse.spike_strength()`
smooths the blast term into `0.5 … 1` instead of `0`, and the shader blends one `spike` weight
into sprite size, energy, colour and the fragment profile instead of branching on it.

The same rule applies to any new form: a per-particle gate that depends on camera distance,
morph progress or a blast is a blink waiting to happen.

## One tool call, one form — and never a jump

Tool events arrive in bursts: a tool that takes three seconds in a human run finishes in
milliseconds in a fast one. In the browser a form change is a key press, so a new morph may cut
the previous one in half; here that would make the swarm snap between shapes.

`GalaxyUniverse.request_form_change()` therefore only *queues* a change. `update()` starts the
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
| 1 | `ColorRect` backdrop | `galaxy_backdrop.gdshader` | add | deep-space dust along the view ray, far stars |
| 2 | `MultiMeshInstance2D` swarm | `galaxy_particle.gdshader` | add | 65 536 stars, one draw call |
| 3 | `MultiMeshInstance2D` motes | `galaxy_motes.gdshader` | add | 48 out-of-focus dust specks |
| 4 | `ColorRect` light | `galaxy_light.gdshader` | add | bloom, photon ring, shockwave, flare, grain |
| 5 | `ColorRect` lens | `galaxy_lens.gdshader` | mix, masked | gravitational lens and event-horizon shadow |
| 6 | `Control` forms | `GalaxyForms.gd` | — | one mark per form, no text |

Layers 1–4 swap to their `_ink` twin on a light page (see **Light theme**); layer 5 already blends
with `mix` and only composites inside the disk around the horizon, so it serves both themes.

Nothing is uploaded per particle: `INSTANCE_ID` is hashed into the eight seeds the forms
consume, and the vertex shader writes the quad position, size, colour and alpha. A frame costs
one instanced draw call for the swarm.

## Deviations

| Original | Port | Why |
|---|---|---|
| GPGPU ping-pong (`position.glsl`, `velocity.glsl`) integrating springs, vortex, blast | the same motion in closed form per vertex: blended target, flow turbulence, collapse pull, blast impulse | a 2D canvas has no persistent compute texture; closed form keeps every particle on the GPU and one draw call |
| UnrealBloom + anamorphic blur chain | bright-pass over the backbuffer's mip chain in `galaxy_light` | no render-target chain in a 2D overlay; the mip taps bloom the star field just as well |
| Final ACES grade, vignette, grain over the whole frame | additive bloom/flare/grain; no global grade | an agent overlay may add light but must not tint or darken the interface behind it |
| The original only ever runs on black | additive twins for the dark theme and `_ink` twins for the light one | an additive pass sums to nothing on a white page, so without the twins the effect is invisible there |
| Letterbox bars (2.39:1) | none | requested |
| Title, telemetry, hint, chapter cards, reticle, form labels | none | requested |
| Synthesized WebAudio score | none | requested |
| Mouse / keyboard / hand gestures, autopilot | tool calls and the agent stream drive the film | it is a background for an agent run |
| 262 144 particles (ULTRA) | 65 536 (mobile: 20 000) | the same perceived density at app resolutions |

## Direction

`GalaxyUniverse` owns time: `on_agent_start` plays the big bang (`rebirth`), the stream raises
energy and spin, each tool start queues a form change, each tool end may detonate, and
`on_agent_end` collapses everything into the horizon for `END_SECONDS` before the overlay fades.
A quiet app cools the field back to its baseline heat.
