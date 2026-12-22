# Liquid Frequency

## Source

A Godot port of the reference web piece `audio-visual/liquid-frequency` (LIQUID FREQUENCY — MAKE SOUND
VISIBLE). The reference is React + React Three Fiber + TypeScript, raymarches its sculpture in GLSL,
integrates its shard cloud with GPGPU float textures, analyses music with a Web Audio FFT, and ships a
scripted 30 s demo score with an intro screen, HUD, wordmark and hotkeys.

This version uses a transparent studio-lit sculpture over the conversation. The host supplies
all text and controls. The effect has no soundtrack.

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
| Click | manual pulse | Energy pulse plus a shockwave |
| Double click | manual drop | Run the full burst and reform sequence |

The four shapes are the reference's four presets, chosen by the run rather than by the `1`–`4` keys:
the first shape of a run is picked from the session id, and a tool reshapes the sculpture once the
previous morph has settled (`MODE_SETTLE_SECONDS`), so tool churn cannot make the metal flicker.

Interaction is drag-to-orbit with inertia, wheel to zoom, click to pulse and double click to burst. The overlay only
listens inside its own rect, so the chat underneath keeps working.

## Architecture

```
LiquidFrequency.gd          VisualEffect: SubViewport + TextureRect, per-frame tick, input, event hooks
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
LiquidState.gdshaderinc     Shared motion, impulses and world-to-object basis
LiquidSdf.gdshaderinc       Blended distance field evaluated by the liquid pass
LiquidBloom.gdshader        Quarter-size highlights and eighth-size halo
LiquidFrequencyPost.gdshader Transparent composite, exposure, tone map and grain
```

`LiquidFrequency.advance()` runs once per frame in this order: engine, camera, sculpture, shards, dust,
orbit rings, shock rings, grading pass. Every material reads the same engine state, so the liquid,
the shards and the post pass cannot drift apart.

## Shape and motion

The studio reacts immediately to a kick. The body follows two exponential
envelopes, `pressure` and `swell`, so even an instantaneous event has an attack.
The phase of the finer surface current integrates independently of the slower
bulk flow. A shear field bends the two capillary waves in object space. Its
analytic gradient only affects the normal at the final ray hit.

A tap records its origin in the same coordinates as the metal. Four recent
impulses retain their own origins, ages and amplitudes as the body turns.
A moving pointer pulls the surface with a short lag. A second, slower
position drives the wake. A click bypasses both delays.

- **Chrome Heart** keeps its three gimbals, variable-width ribbons and pulsing
  core. `LiquidSculpture` computes each ribbon basis and the five satellite
  spheres once per frame, including during morphs.
- **Mercury Ocean** has six droplets. A capillary ripple forms at the contact
  line as a droplet leaves or rejoins the surface. All coordinates remain
  continuous across the poles.
- **Shattered Reality** follows the same trefoil in `LiquidShards.knot` and
  `LiquidDust.dust_pos`. A table of 512 moving frames with a duplicate
  endpoint lets crystals travel at different speeds along a closed curve.
  Three finer particle streams wind around its tangent.
- **Singularity** keeps a circular eclipse in the view plane. The two
  narrow light filaments use integer angular frequencies so the seam closes.
  Orbiting dust clamps its history to the last respawn.

At the burst, launch directions sample a Fibonacci sphere independently of
shard size and speed. Six streams start in a plane tilted towards the viewer.
Their orientation stays fixed in the world while the camera moves. Outer
particles follow the inner ones back. Excess crystals shrink during capture,
leaving space for the returning metal.

## Rendering and cost

The sculpture traces the field inside a bounding sphere. The last two
distances refine the ray hit before six centered samples estimate the normal
and curvature. Curvature and incident angle control the reflection footprint.
The studio filters each strip light while keeping its integrated brightness
stable. High quality traces a second reflection and softens partial hits.

The shader projects the actual hit into the depth buffer. Compatibility needs
the clip depth mapped from [−1, 1] to [0, 1]. Crystals, dust, gimbals and shock
rings use hardware depth tests, including in the openings between ribbons.
The unindexed crystal mesh carries radial normals. Each facet blends towards
those normals within a narrow screen-space bevel.

The transparent target stores gamma-encoded radiance divided by `LF_HDR_MAX`
(3.0). Nested viewports extract highlights at quarter size and blur them at
eighth size. On the two higher tiers the grading pass filters high-contrast
edges along their tangent and combines three bloom radii. Dispersion only
applies to solid portions of the surface. The parent opacity scales both
the body and the glow, leaving the surrounding chat visible.

| Tier | March steps | Crystal clusters | Trails | Segments per trail | Bloom | MSAA |
|---|---:|---:|---:|---:|---|---|
| High | 96 | 1444 | 9000 | 5 | Yes | 2× |
| Medium | 76 | 784 | 6000 | 3 | Yes | Off |
| Low | 56 | 324 | 3500 | 2 | Off | Off |

Each cluster draws five crystals through one MultiMesh. Dormant clusters
skip the spring solve and retain a zero transform. The dust uses a second
MultiMesh. Each vertex evaluates its age on the orbit. The projected tangent
sets the width, with reduced opacity for subpixel trails. Light mode uses
a steel-blue trail body and a reflective tip.

The camera fits the shorter side of the viewport. Adaptive resolution
follows the refresh rate and any explicit frame cap. Only the render targets
resize, so pointer coordinates and drag inertia remain in display space.

## Verification

Run the unit scene from the repository root.

```powershell
godot --headless --path . res://agent/test/visual/liquid_frequency/LiquidFrequencyTest.tscn
```

Run the same scene without `--headless` to check real MultiMesh transforms
and read back the depth probe before, inside and behind the liquid surface.
For an interactive check, open [VisualEffectPreview.tscn](../../../test/visual/VisualEffectPreview.tscn)
in Godot and select **Liquid Frequency**.
For visual review, check all four modes, the transitions and the full climax on
both themes. Verify that changing resolution keeps the pointer and image aligned
and that fading the parent removes the halo along with the sculpture.
