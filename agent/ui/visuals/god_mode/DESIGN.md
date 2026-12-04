# GOD MODE — a GPU particle universe

Godot port of the WebGL piece `space/god-mode`. A universe of stars assembles out of a big
bang, spins up, collapses into a black hole, detonates and re-forms as a new shape while the
agent run streams, calls tools and finishes.


## Layers

| Order | Node | Shader | What it paints |
|---|---|---|---|
| 1 | `ColorRect` backdrop | `gm_backdrop.gdshader` | Deep-space gradient, two runs of distant stars sampled along the view ray, a galactic band with absorbing dust lanes. |
| 2 | `MultiMeshInstance2D` stars | `gm_particle.gdshader` (layer 1) | The universe: 60k star sprites, one quad each. |
| 3 | `MultiMeshInstance2D` gas | `gm_particle.gdshader` (layer 2) | Nebula gas riding the same forms, large and dim. |
| 4 | `MultiMeshInstance2D` motes | `gm_particle.gdshader` (layer 3) | Out-of-focus dust next to the lens, bokeh discs. |
| 5 | `ColorRect` post | `gm_post.gdshader` | Gravitational lens, event horizon and photon ring, shockwave, bloom, anamorphic flare, chromatic aberration, grade, vignette, grain, cinemascope bars. |

`gm_common.gdshaderinc` holds the hashing, value noise, rotation and star palette shared by
all three shaders.

## No per-particle data

Nothing is uploaded per particle. `INSTANCE_ID` is hashed into per-particle seeds, and the
five forms are generated procedurally from those seeds inside the vertex shader:

- `DUST` — the birth cloud, a lumpy shell.
- `GALAXY` — a two-arm density wave with an exponential disk haze and a dense bulge.
- `NEBULA` — a fractal shell, wide and soft.
- `HELIX` — a double helix with base pairs.
- `SINGULARITY` — a thin accretion disk with polar jets.

The CPU only pushes scalars: `form_weights`, `collapse`, `blast`, `spin`, `turbulence`,
`energy`, `exposure`, the camera basis and the pointer. Positions, sizes, colours,
diffraction spikes and the horizon swallow are all per-vertex work, so a frame costs one
instanced draw call per layer no matter how many stars are alive.

## Direction

`GodModeDirector` owns time. It runs one act timeline and one camera rig, and the effect
forwards agent events into it:

| Act | Trigger | What the frame does |
|---|---|---|
| `BIRTH` | run start | Big-bang flash, cloud → galaxy, camera cranes down from far away. |
| `DRIFT` | after birth | Slow differential rotation, stream chunks raise energy and spin. |
| `SPIN` | idle cycle | Vortex: faster differential rotation, tighter letterbox. |
| `COLLAPSE` | tool start | Matter shears inward and flattens into a disk; the post lens grows a shadow and a photon ring. |
| `DETONATE` | tool end | Radial impulse, white hit, expanding shockwave, camera kick, bullet-time pull-back. |
| `REFORM` | after a blast | The blast decays, the camera returns, the universe morphs to the next form. |

Each form has its own shot (`SHOTS`): lens, orbit angle, dutch tilt and off-axis lens shift,
so GALAXY is a wide 3/4 hero, NEBULA is a close wide-angle, HELIX is a dutch-angle close-up
and SINGULARITY looks down on the disk. Channels are critically damped springs, so shots
blend instead of cutting. Acts resolve on their own timers so a burst of tool events cannot
freeze the film; `COLLAPSE` holds while a tool is actually running.

A run ending (`on_agent_end`) collapses everything into the horizon and holds for
`END_SECONDS` before the base fade starts.

## Interaction

The overlay ignores the mouse (like every other effect) but reads the global pointer:
moving it pushes particles aside with a swirl and bends space through a micro-lens in the
post pass, and the push strength decays when the pointer stops.

## Budget

`GodMode.particle_counts()` picks the star, gas and mote counts. Mobile (`OS.has_feature("mobile")`)
gets about a quarter of the particles; the full pipeline still runs. Bloom uses the
screen-texture mip chain, so there is no separate downsample ping-pong.
