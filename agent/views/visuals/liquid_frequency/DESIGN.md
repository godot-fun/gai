# Liquid Frequency

## Source

A Godot port of the reference web piece `audio-visual/liquid-frequency` (LIQUID FREQUENCY — MAKE SOUND
VISIBLE). The reference is React + React Three Fiber + TypeScript, raymarches its sculpture in GLSL,
integrates its shard cloud with GPGPU float textures, analyses music with a Web Audio FFT, and ships a
scripted 30 s demo score with an intro screen, HUD, wordmark and hotkeys.

This port keeps the sculpture, the material, the physics and the choreography, and drops everything
that is interface: no text, no HUD, no intro, no music.

## Design Intent

The agent run replaces the music. An agent produces the same *shape* of signal a track does — sparse
loud events (tool calls), a continuous stream (prose), quiet stretches, and a build-up that resolves —
so the reference's feature frame is rebuilt from `AgentEvents` instead of an FFT:

| Agent event | Reference channel it replaces | Visual response |
|---|---|---|
| Turn start | a bar boundary | Medium beat: shockwave across the metal, shards pushed out |
| Streamed characters | spectrum energy | Treble and mid rise: surface shimmer, faster flow, shards released into a stream |
| A sentence ending inside the stream | a snare hit | Soft beat |
| Tool call started | a kick drum | Hard beat, bass surge, build-up charge, and the tool's own shape |
| Tool call finished | a hi-hat | Medium beat |
| Message complete | a clap | Hard beat |
| Chat entry added | a low transient | Soft beat |
| Run finished | the drop | The climax: burst, scatter, gather, reform — then the overlay fades |
| Pointer moving | — | A bump is pulled out of the liquid under the cursor |
| Double click | manual pulse | Energy pulse plus a shockwave |

The four shapes are the reference's four presets, chosen by the run rather than by the `1`–`4` keys:
the first shape of a run is picked from the session id, and a tool reshapes the sculpture once the
previous morph has settled (`MODE_SETTLE_SECONDS`), so tool churn cannot make the metal flicker.

Interaction is drag-to-orbit with inertia, wheel to zoom, and double click to pulse. The overlay only
listens inside its own rect, so the chat underneath keeps working.

## Architecture

```
LiquidFrequency.gd          VisualEffect: SubViewport + container, per-frame tick, input, event hooks
LiquidFrequencyEngine.gd    Shared per-frame state and the studio light rig; pushes uniforms
LiquidFrequencySignals.gd   Agent events → bass / mid / treble / kick / onset / energy / tension
LiquidFrequencyClimax.gd    pre → burst → scatter → gather → reform state machine
LiquidFrequencyCamera.gd    Aspect-fitted orbit camera, drag inertia, zoom, kick shake, cursor ray
LiquidSculpture.gd          Bounding sphere for the raymarch, plus per-frame uniforms
LiquidShards.gd             Seeded shard cloud: CPU spring-damper, one MultiMesh
LiquidDust.gd               Analytic dust trails: one MultiMesh, all motion in the vertex shader
LiquidOrbitRings.gd         SINGULARITY's gimbal rings
LiquidShockRings.gd         Pool of eight expanding energy rings
LiquidStudioEnv.gdshaderinc The procedural photo studio and the chrome BRDF
LiquidSdf.gdshaderinc       The liquid SDF (all four modes) and the occlusion test
```

`LiquidFrequency.advance()` runs once per frame in this order: engine, camera, sculpture, shards, dust,
orbit rings, shock rings, grading pass. Every material reads the same engine state, so the liquid,
the shards and the post pass cannot drift apart.

## Transparent Overlay

The reference is a full-screen experience with a near-black void behind the sculpture. This overlay
sits on top of the chat, so it stays transparent instead:

- The sculpture `SubViewport` uses `transparent_bg` and a clear-colour environment, so the scene
  carries its own coverage in alpha.
- `LiquidFrequencyPost.gdshader` outputs `alpha = scene coverage + haze`, never 1.0. Only the body,
  the shards, the dust and the rings draw anything; everywhere else the interface shows through.
- The void behind the sculpture survives as a faint cool haze: `HAZE_CORE_ALPHA` (0.24) at the
  sculpture, falling to `HAZE_RIM_ALPHA` (0.04) at the frame edges, so the chrome keeps something to
  read against while buttons and prose stay legible underneath.
- Additive surfaces had to change: a purely additive dust trail or shock ring contributes no alpha,
  so it would vanish in the composite. Both are now drawn `over` with their own strength as alpha,
  which reads like the reference's additive glow on the dark theme and brightens rather than hides
  the prose on the light one.
- The metal follows the interface theme: `LIGHT_CHROME_GAIN` (0.72) dims the studio on the light
  theme so the chrome's highlights do not wash into white panels; the dust keeps a lower profile
  there (a white trail cannot brighten a white panel) and the film grain is halved and weighted by
  the overlay's own alpha, so the prose underneath never looks dirty.

## What the Compatibility Renderer Forces


The project renders with `gl_compatibility`. Three things the reference does on the GPU are not
available there, and each has a documented stand-in:

1. **No custom fragment depth.** The reference writes `gl_FragDepth` from its raymarch so shards and
   particles depth-sort against the liquid. Writing `DEPTH` compiles but is ignored in this renderer,
   and the bounding sphere's own depth is far too large to stand in. Instead the liquid is drawn first
   (render priority 0) and every surface that can fall behind it — shards, dust, orbit rings — asks
   `liquid_occludes()` in the shard SDF include: a one-line billboard gate rejects almost every
   fragment, and only view rays that cross the body pay for a short sphere trace.
2. **No compute shaders or float render targets.** The GPGPU shard sim becomes the same
   spring-damper, forces and per-shard staggered mode switch, integrated in GDScript over packed
   arrays at 30 Hz. Shard counts are therefore far below the reference's 4096 (see
   `LiquidFrequencyQuality`): each simulated mote draws a three-crystal cluster so the cloud still
   reads dense.
3. **No HDR buffer.** An unshaded `ALBEDO` is written straight into an LDR target, so every metal
   shader encodes `linear / LF_HDR_MAX` (gamma 2.2) and the grading pass decodes it with the same
   constant. That keeps three stops of highlight headroom, which is what makes strip-light
   reflections blow out to white like the reference. Bloom is the viewport's own glow, level-weighted
   to the reference's wide radius, driven per frame from `bloom_intensity()`.

The grading pass decodes the scene to linear, applies the reference's exposure flash, ACES fit, cool
shadow grade, vignette and perceptual grain, and encodes again at the end.

## Fidelity Audit

Every reference module was re-read against this port. What the audit changed:

| Issue found | Fix |
|---|---|
| `uRimDir` used `+basis.z`, the opposite of Three.js' `getWorldDirection()` | the rim light now points along the way the camera looks, so it sits behind the subject |
| The orbit rings used `EULER_ORDER_YXZ`; Three's `rotation.set(x, y, z)` is XYZ | `EULER_ORDER_XYZ` |
| Shock rings had no occlusion test — the reference hides them behind the liquid with the depth buffer it writes | `LiquidShockRing.gdshader` includes the SDF and discards where the body is in front; the rings get the shared uniforms each frame |
| The occlusion gate radius (1.75) was smaller than MERCURY OCEAN's flung droplets and the outer heart satellites | raised to 2.4, matching where the SDF can actually reach |
| The dust was drawn before the orbit rings | draw order now liquid → shards → orbit rings → dust → shock rings, as in the reference (opaque rings, then additive dust) |

Everything else matched line for line: all four mode SDFs with every constant, the studio environment
and the chrome BRDF, the raymarch (step budget, hit epsilon, closest-approach anti-aliasing, AO,
second bounce, energy veins), the shard forces (spring, damping, swirl, cursor repulsion, impulses,
speed clamp, scale easing, staggered mode switch), the analytic dust orbits and trails, the shock-ring
profile, the orbit-ring table, the camera rig (aspect fit, inertia, elevation easing, shake, cursor
proxy sphere), the adaptive quality thresholds, and the climax timings.

Deliberately not ported: the audio pipeline (`AudioEngine`, `FeatureExtractor`, `DemoSynth`,
`demoScore`, `DemoConductor`), every piece of interface (`HUD`, `Intro`, `Overlays`, `global.css`,
the store's UI state), the keyboard and mobile gestures that only drive that interface (aspect
framing, cinematic mode, per-mode keys), and the dev hooks (`__lf.bench`, `__lf.scrub`).

## Performance

The effect runs on top of a live chat, so its per-frame cost is kept well inside a 60 Hz budget and,
more importantly, *flat*: a spike is what reads as stutter, not the average.

- **The shard simulation runs once per rendered frame**, like the reference's `useFrame`, with the
  step clamped to 1/30. An earlier 30 Hz step halved the CPU cost but made the cloud move at half the
  frame rate, which was the main source of visible judder.
- **Seed-only terms are precomputed once** in `LiquidShards.build()`: the spin axis, the knot frame,
  `pow` radii, the far-ring radii, the hidden direction, and `cos`/`sin` of every seed angle. Branch
  angles of the form "seed + global" then cost a multiply instead of two transcendentals per shard.
- **Uniform payloads are rebuilt in place** (`wave_vectors`, `mode_weight`, the key direction, the
  accent) instead of allocating a fresh array per material per frame.
- **Every pipeline is prewarmed** behind a hidden container for three frames when the effect is
  created (`prewarm()`). Without it the first visible frame — and the first beat, when the shock
  rings draw for the first time — stalled for tens of milliseconds while Godot built its pipelines.
- **One mote is a five-crystal cluster** (`LiquidShards.SATELLITES`). The port simulates fewer shards
  than the reference's 4096, so each simulated mote draws more crystals to keep the cloud dense.
- **The adaptive render scale follows the panel**: thresholds are a fraction of
  `DisplayServer.screen_get_refresh_rate()`, so a 144 Hz display does not get treated as "slow" the
  way the reference's fixed 47/58 fps pair would.
- **The signal mapping keeps a music-like range**: `ENERGY_GAIN` scales the smoothed energy to the
  0-0.7 band an FFT analysis reports, so a tool call punches the sculpture without dissolving the
  shard cloud (SHATTERED REALITY's spring weakens with energy, exactly like the reference).

Measured on the CI machine (RTX 4090, 2560x1440, high tier, vsync off, 1444 motes): 3.0 ms per frame
for CHROME HEART, 3.7 ms for SHATTERED REALITY, 3.5 ms for SINGULARITY, 3.6 ms average / 6.2 ms worst
during a climax. The shard integration is 2.4-2.6 ms of that in the two modes where every mote is
visible.

## Verification

Unit tests: `godot --headless --path . res://agent/test/visual/liquid_frequency/LiquidFrequencyTest.tscn`
(registration, event mapping, climax phases, camera fit, shard seeding, tiers, HDR round trip,
occlusion wiring, transparent compositing, theme handoff, draw order, "no audio, no text").

Visual checks were done by rendering the effect offscreen at 1600×900 and 2560×1440 through the four
shapes, a full climax, and over both a light and a dark fake chat: the chrome reads correctly, shards
and dust sort behind the body, the four shapes morph, the burst/gather/reform sequence runs end to
end, and the chat text and buttons stay readable through the overlay. Frame times are in the
Performance section above; the first visible frame after the prewarm costs the same as every other
frame.
