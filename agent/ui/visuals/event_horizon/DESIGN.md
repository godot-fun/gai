# EVENT HORIZON — Godot port

A black hole that consumes the page it lives on. This is a direct Godot port of the
WebGL film in `space/event-horizon` (React + Three.js + GSAP), keeping its physical
model, its eight-phase sequence (about 21 s in this port), its debris physics and its post chain.

## What is physical

- **Black hole** (`eh_blackhole.gdshader`): every pixel's light ray is integrated
  backwards through Schwarzschild space-time with the photon-orbit equation in Binet
  form `x'' = -3/2 · h² · x / r⁵` (r_s = 1) using RK4. Shadow size, photon ring, the
  far side of the disk bent over and under the hole and the gravitational lensing of
  the background sky all fall out of the integration. Nothing is painted on.
- **Relativistic disk light**: Doppler beaming (`I ∝ D⁴`), colour-temperature shift,
  gravitational redshift, a Shakura–Sunyaev-like temperature profile, Keplerian
  advected turbulence and orbiting hot spots.
- **Page handover** (`EventHorizonDebris`): the live app controls tremble and lean
  towards the hole with an accelerating shake: the tremor envelope eases in with
  `power2.in` over 2.7 s and drives both the amplitude (`tremor^1.9`) and the shake
  frequency (`0.6 + 7.5·tremor^2.2` rad/s), so the page starts with a barely visible sway
  and winds up slowly; the envelope is then held at 1.0 until an element is released, so
  the shake never eases off before take-off, then each one is replaced by a single snapshot quad that accelerates
  along a short unwinding spiral into the shadow. The page keeps its own pixels on the
  way in; nothing is recoloured.
- **One overlay, no sky**: the effect paints on the same shared overlay as every other
  visual effect, above the interface, and may cover whatever is behind it. Host scenes are
  never modified for it. It paints no background at all — no stars, no nebula, no veil, and
  nothing follows the pointer.
- **Content-driven coverage**: the final grade is premultiplied and its opacity is derived
  from what the hole actually draws (shadow silhouette, near disk, emissive light, piece
  alpha). Where the observatory has nothing to show the pixel stays transparent, so the page
  only disappears under the hole itself; once the film owns the screen (`u_fullscreen = 1`)
  the output is fully opaque and the dive blacks everything out.
- **Depth order**: text and icons are the *front* of the interface, so page matter is drawn
  into the debris **front** layer (`front_color`) — the black hole is the backdrop they
  fall into, never a lid over them. A control that is still trembling is drawn as its own
  snapshot quad on top of the shadow from the first frame of the film, so the page reads
  over the hole while it waits to be taken; the released quad leaves from that same shaken
  position. The quads also blur into noise as they sink (`burn` rises with `1/r`) and
  stretch along the fall (tidal term), so what reaches the photon ring is a dissolving
  smear of page pixels instead of an intact UI chip.
- **Fresh page snapshot**: the snapshot the quads sample is re-captured when the run ends
  (`snapshot_stale`), so the pieces carry the finished answer instead of the page as it
  looked when the overlay booted.
- **No blink on the way in**: the overlay only starts painting once the boot snapshot
  exists (`view_wanted and snapshot_ready`), and it materialises with a `u_cover` cross-fade
  instead of a brightness pop, so the appearance is one smooth fade. A snapshot needs the
  overlay hidden for exactly one drawn frame; the film's re-capture is that single frame
  right before `ACTIVATING`, never a visible hide-and-show in the middle of the intro.
- **Beams** (`eh_beam.gdshader`): the quad shrinks as it falls — by the time it reaches
  the shadow it is gone — and at the rim it bursts into golden additive light streaks
  that orbit just outside the shadow in the disk plane and fade into the horizon.
  Each ray is a spindle — pointed at both tips and widest in the middle
  (`sin(x·PI)` envelope in `eh_beam.gdshader`) — and carries its own orbital rate, length,
  width and warm gold tone, so the ring
  fills in gradually as many separate filaments instead of rotating as one texture.
  Rays are spawned only near the ring and are never drawn over the shadow; the orbit is
  counter-clockwise in screen space (`angle -= omega * dt` with y pointing down). This replaces the web build's differential-gravity shard simulation with a
  small, deterministic model that cannot leave debris stuck or flying away.
- **Eruptive ring motion**: every filament owns its own outward kick, orbital rate, arc
  length, brightness pulse and spawn delay, and the ring is periodically fed by extra
  burst waves; filaments arch outwards, are reeled back by the disk's pull and settle
  onto the photon ring, so the outer light looks like an eruption instead of a clean
  rotating hoop.
- **Turbulent disk surface**: on top of the physical flow the disk shader adds eruptive
  streamers, a second braided fine-flow layer, impact flares (`u_burst`), an angle-warped
  ring pattern and a ragged, breathing outer rim, so the outer disk no longer reads as
  evenly spaced concentric arcs.
- **Parallel universe** (`eh_universe.gdshader`): analytic luminous ring, star with
  diffraction spikes and anamorphic streak, three lit worlds, rings, nebula vortex.

## What is an artistic approximation

- The disk is thin with an emissive haze slab; turbulence is noise advected at
  Keplerian speed (two cross-faded flow layers so shear stays bounded).
- The "page" is the live app UI captured to an image (`capture_snapshot`), rendered as
  snapshot quads so the falling pieces keep the app's exact colours.
  Its dark background is keyed out so the observatory shows through, exactly like a
  DOM page sitting above the WebGL canvas.
- HDR is emulated with `use_hdr_2d` SubViewports; post is a hand-written chain.

## Files

| Web (Three.js) | Godot |
|---|---|
| `systems/params.ts` | `EventHorizonParams.gd` |
| `gl/CameraRig.ts` | `EventHorizonCamera.gd` |
| `systems/Quality.ts` | `EventHorizonQuality.gd` |
| `systems/Physics.ts` | `EventHorizonPhysics.gd` (field helpers) |
| `systems/GravityEngine.ts` + `gl/Debris.ts` | `EventHorizonDebris.gd` (tremble → quad flight → orbiting beams) |
| `gl/Renderer.ts` + `FullscreenPass` | `EventHorizonPipeline.gd` |
| `systems/Director.ts` + GSAP | `EventHorizonTimeline.gd` + `EventHorizon.gd` |
| `gl/shaders/blackhole.frag` | `eh_blackhole.gdshader` |
| `gl/shaders/sky.frag`, `Bake.ts` | `eh_sky.gdshader`, `eh_noise.gdshader` |
| `gl/shaders/universe.frag` | `eh_universe.gdshader` |
| `gl/shaders/world.frag` | `eh_world.gdshader` |
| `gl/shaders/shard.*`, `particle.*` | `eh_shard*.gdshader`, `eh_beam.gdshader` |
| `gl/shaders/prefilter/down/up/trail/final` | `eh_prefilter/down/up/trail/final.gdshader` |
| `gl/shaders/dust.*` | `eh_dust.gdshader` |
| `stars.glsl`, `lens.glsl` | `eh_common.gdshaderinc` (stars, heat ramp, sky uv) |

## Director

`IDLE → ACTIVATING → DISTORTING → FRAGMENTING → ACCRETING → CROSSING →
blackout → IDLE`

One timeline per sequence, owned by `EventHorizon`, driven by a wall clock so the
film keeps its authored beats even when a frame runs long. Starting anything
kills the previous timeline, so replays cannot stack.

Agent lifecycle: while a run is drawing its answer the overlay shows the observatory
alone — the page is neither measured nor torn. When the run ends (`on_agent_end`) the
whole film plays, reaches the dive through the horizon with a short blackout and then
`rebuild` restores the page. There is no parallel-universe epilogue.

The effect carries no on-screen HUD, labels, buttons or sound: only the black hole and
the film itself are drawn. Shortcuts stay available while the effect is visible.

## Shortcuts

| Action | Shortcut |
|---|---|
| Destroy reality (play the film) | `Space` / `Enter` |
| Rebuild reality (return to the page) | `R` |
| Replay the film | `D` |
| Quality AUTO/LOW/MED/HIGH/ULTRA | `Q` |
