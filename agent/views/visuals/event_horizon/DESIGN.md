# EVENT HORIZON

A black hole consumes the live page over 20.7 seconds. The Godot renderer builds on
the ray integration and debris model from the WebGL film in `space/event-horizon`.

## Camera and light

- **Shadow and photon ring**. The black hole shader integrates each ray backwards
  using RK4 and `x'' = -3/2 · h² · x / r⁵` in units of Schwarzschild radii. A ray
  starting at distance D with unit velocity has `E² = 1 - h²/D³`. The camera solves
  `h/E = 1.5√3` and passes the critical impact parameter to the shader. A narrow
  emission profile around that value keeps the ring continuous at lower render
  scales. Projected debris uses the same cone.
- **Idle camera**. The centre of the shadow stays anchored to the page.
  The camera coasts inward, opens the lens to hold the silhouette steady,
  then drops toward the disk with the primary body. During the first pass
  in widescreen (16∶9), the shadow grows from 34% to 95% of the frame height. Near the
  turning point the camera banks and climbs above the disk. Each pass
  takes 11.6 s of disk time. The bank changes sign and the depth varies
  between passes. Reduced motion locks the bank at −12.5°, holds the
  camera still, disables foreground flybys and slows idle flow to 28%.
- **Foreground**. Two persistent MultiMesh batches project rocks and dust
  through the same off-axis lens. Three loose groups pass close to the
  observer along the long axis of the window. The fragment shader traces
  an eroded surface in each rock's rotating local coordinates. Dust trails
  project both ends of a shutter interval. Forward travel stays monotonic
  and wraps at 256 columns, a whole number of cycles for each drift rate.
  The world pass projects a column of backlit gas along the same path and
  streaks the periphery as the observer accelerates. The rim stays sharp.
- **Idle light**. A bright arc travels along the critical curve. The front of
  the arc diffracts into a small cross. As it passes a pole, a knot of blue
  plasma moves up that jet with a delay proportional to its height. The
  approaching disk lane masks the arc. The lens still shows the cooler
  underside of the disk and its secondary image against the shadow.
- **Magnetic loops**. Two static MultiMesh batches share a shader and draw
  into the world target before bloom. Twelve groups of strands rise and
  fold over the disk. One third of the grains follow the same paths while
  the others orbit on inclined planes. The shader projects both populations
  through the current camera and fades the far side against the disk and
  shadow. Instance counts follow the quality tier. Small windows can spend
  up to the tier's 720p pixel budget on resolving the strands. The adaptive
  scaler gradually removes this extra sampling as it approaches its floor.
- **Idle tidal disruption**. Three incoming bodies follow staggered tracks
  with periods of 11.6, 8.7 and 7.1 seconds on the idle flow clock. Each
  changes its approach, temperature and inclination after its tail fades.
  The longest track carries a large rocky body. Gas strips away first.
  A near-side bulge forms, seams heat up and 86 Voronoi plates tumble
  independently. A dense remnant stretches into a final arc under the
  foreground disk. While the disk darkens, a compression wave concentrates
  light at the limb. Surrounding rocks split and the rain of dust accelerates
  along its existing paths. A delayed pulse travels up the polar jets.
- **Idle geometry**. The bodies share a single indexed shell, with matching
  edges, a pivot per plate and separate normals for the newly exposed sides.
  The remnant and the gas reuse the same subdivided strip. The five tidal MultiMesh
  batches and the remnant share the world target, the baked noise and the
  disk occlusion texture. Absolute orbit times keep plates and filaments
  aligned through skipped frames and changes in screen shape. Lower tiers
  thin the loose rocks, dust and complete bundles of streams while retaining
  the entire shell and the last core. The film fades out these layers during
  its opening camera move. Idle material never uses a page snapshot.
- **Lensed galaxy**. Escaping rays look into a single rotating spiral
  galaxy. A first-order correction continues each ray past the integration
  sphere along its outgoing tangent. That keeps adjacent rays on different
  final steps from splitting a thin arc. One nucleus gives rise to several
  images of opposite parity. Pixel derivatives in the source plane soften
  the finest structure where the lens compresses it.
- **Collapse during idle**. The outer field responds first as the large
  body approaches the disk. The galaxy stretches into arcs and dims as the
  core falls through. Two populations of stars and a diffuse veil follow
  curved paths that tighten inward. As the dark edge advances, individual
  bundles compress, turn from blue to gold and disappear at different
  times. The flow accelerates without reversing
  between encounters. The galaxy approaches the optical axis every 11.6 s of
  disk time and switches sides on successive orbits. Narrow windows turn
  the source plane to keep the nucleus in frame. Travel wraps every 1024
  units and angular time wraps every 200π seconds to preserve precision.
  Reduced motion also attenuates the shear and the change in brightness.
- **Film handover**. The first 2.3 s ease the framing and light back to the
  film camera at −8°. The camera centres the shadow from 9.4 to 11.9 s,
  pulling back and banking to −19° to take in the entire outburst. At 12.2 s the camera gains elevation
  and banks through +12° to +47° during the dive. Reduced motion skips the
  camera roll, stellar flyby and pullback, suppresses shake and
  attenuates the eruption.
- **Tidal disruption**. From 0.18 to 7.98 s a star traces an inclined spiral.
  Its receding half sits behind the near disk. The analytic wake samples the
  orbit at earlier angles, so dropped frames never break the trail. The
  projected orbit rotates on narrower windows to keep the star in view.
- **Polar jets**. The ray integrator interpolates the closest approach to
  the spin axis between adjacent steps. At each crossing, the accumulated
  disk opacity attenuates the light of the jet. A turbulent sheath surrounds
  a thin core with travelling knots. From 11.04 s the disk dims, leaving the
  photon ring visible. At 11.8 s the pulse starts at both poles. The same
  clock drives a refractive wave that lights the distant dust.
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
- **Shared overlay**. The observatory has a transparent background. At 8 s the
  film starts covering the screen. From 8.3 to 11.1 s escaping rays gradually
  reveal the baked blue sky through the gravitational lens. This atlas
  stays hidden during ordinary page use. The idle galaxy adds light to the
  black hole pass without a separate background viewport. The final pass
  samples the screen at the original pixel and nearby coarser mip levels.
  Local contrast preserves strokes and icons even inside the expanding
  shadow. Flat areas of the shadow stay opaque. The page coordinates stay
  fixed. The film bypasses this protection once debris takes over.
- **Crossing**. Stratified radial samples stretch the disk into the dive. A
  widening aperture reveals three twisted streams and two depths of light
  streaks. The tunnel uses log radius so motion accelerates away from its
  centre. At 19 s the vertical aperture closes first, leaving a narrow line
  of light that contracts horizontally into a point before blackout.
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
- **Page snapshot**. The overlay fades in once the initial capture is ready.
  The film uses that stable texture. A normal completion queues a fresh
  capture after the overlay is hidden to avoid a blink during the handover.
- **Beams** (`eh_beam.gdshader`): the quad shrinks as it falls — by the time it reaches
  the shadow it is gone — and at the rim it bursts into golden additive light streaks
  that orbit just outside the shadow in the disk plane and fade into the horizon.
  Each ray is a spindle — pointed at both tips and widest in the middle
  (`sin(x·PI)` envelope in `eh_beam.gdshader`) — and carries its own orbital rate, length,
  width and warm gold tone, so the ring
  fills in gradually as many separate filaments instead of rotating as one texture.
  During collapse the remaining sparks cross the shadow and fade at the centre.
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

- Integrated ray directions determine the images of the distant source.
  The sweeping shear, its eclipse and the curved streams of nearby light
  are timed to the infall for dramatic effect.
- The idle flyby is choreographed. The camera always turns outside the
  horizon. The speed of nearby matter and peripheral shutter blur exaggerate
  depth. The completion film owns the final plunge.
- The idle capture uses analytic orbits in the camera plane and a fractured
  mesh. The illumination and time offsets approximate a tidal flow. There is
  no fluid solver or self-gravity calculation for the incoming body.
- The magnetic loops, travelling limb arc, stellar inspiral, jet emission,
  surface ripples, shock and tunnel are artistic models. The projected wake
  uses shadow radii and the wind follows the camera's impact plane.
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
| Polar outflow, limb arc, illuminated dust and corona | `eh_plasma.gdshaderinc` |
| Magnetic loops and orbiting grains | `eh_magnetic.gdshader` |
| Idle capture schedule and shared shell geometry | `EventHorizonInfall.gd` |
| Shared projected orbit and occlusion | `eh_capture.gdshaderinc` |
| Tidal fractures and compressed core | `eh_crust.gdshader`, `eh_nucleus.gdshader` |
| Stripped gas, grains and interplanetary debris | `eh_infall.gdshader`, `eh_gravel.gdshader` |
| Foreground rocks and dust | `eh_passage.gdshader` |
| Lensed galaxy and collapsing starlight | `eh_lensing.gdshaderinc` |
| Stellar inspiral and wake | `eh_encounter.gdshaderinc` |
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

The director advances one timeline with the same capped time step as the debris.
During an agent run only the observatory is visible. The four debris targets
and both glow trail targets stay disabled throughout idle. Hiding the overlay
stops the black hole, world and bloom passes. Completion starts the film.
At 20.7 s `finish_film` restores the controls and hides the overlay. The manual
rebuild shortcut can end the sequence early.

The effect carries no on-screen HUD, labels, buttons or sound: only the black hole and
the film itself are drawn. Shortcuts stay available while the effect is visible.

## Shortcuts

| Action | Shortcut |
|---|---|
| Destroy reality (play the film) | `Space` / `Enter` |
| Rebuild reality (return to the page) | `R` |
| Replay the film | `D` |
| Quality AUTO/LOW/MED/HIGH/ULTRA | `Q` |
