# STELLAR FIELD — a GPU particle universe over the app

Godot port of the WebGL piece `space/god-mode`. A universe of stars assembles out of a big
bang, spins up, collapses into a black hole, detonates and re-forms as a new shape while the
agent run streams, calls tools and finishes.

The effect covers the frame but **draws no background**: every layer only adds light, so the
buttons, the text and the chat behind it stay visible and readable while the stars float in
front. The single pass that replaces pixels is the lens, and only inside the disk around the
horizon.

## Layers

| Order | Node | Shader | Blend | What it paints |
|---|---|---|---|---|
| 1 | `ColorRect` sky | `sf_backdrop.gdshader` | add | Distant stars sampled along the view ray, a galactic band and its absorbing dust lanes. Light only, no gradient or vignette. |
| 2 | `MultiMeshInstance2D` stars | `sf_particle.gdshader` (layer 1) | add | The universe: one quad per star. |
| 3 | `MultiMeshInstance2D` gas | `sf_particle.gdshader` (layer 2) | add | Nebula gas riding the same forms, large and dim. |
| 4 | `MultiMeshInstance2D` motes | `sf_particle.gdshader` (layer 3) | add | Out-of-focus dust next to the lens, bokeh discs. |
| 5 | `ColorRect` light | `sf_light.gdshader` | add | Bloom, photon ring, detonation shockwave, anamorphic streak, white hit. |
| 6 | `ColorRect` lens | `sf_lens.gdshader` | mix, masked | Gravitational lens, event horizon shadow, pointer micro-lens. Composited back only inside a soft disk around the hole. |

`sf_common.gdshaderinc` holds the hashing, value noise, rotation and star palette shared by
all of them.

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

`StellarFieldDirector` owns time. It runs one act timeline and one camera rig, and the effect
forwards agent events into it:

| Act | Trigger | What the frame does |
|---|---|---|
| `BIRTH` | run start | Cloud → galaxy, camera cranes down from far away. |
| `DRIFT` | after birth | Slow differential rotation; stream chunks raise energy and spin. |
| `SPIN` | cycle | Vortex: faster differential rotation, closer lens. |
| `COLLAPSE` | tool start | Matter shears inward and flattens into a disk; the lens grows a shadow and a photon ring. |
| `DETONATE` | tool end | Radial impulse, white hit, expanding shockwave, camera kick, bullet-time pull-back. |
| `REFORM` | after a blast | The blast decays, the camera returns, the universe morphs to the next form. |

Each form has its own shot (`SHOTS`): lens, orbit angle, dutch tilt and off-axis lens shift,
so GALAXY is a wide 3/4 hero, NEBULA is a close wide-angle, HELIX is a dutch-angle close-up
and SINGULARITY looks down on the disk. Channels are critically damped springs, so shots
blend instead of cutting.

### Acts may not cut each other short

Tool events arrive in bursts — a tool that takes three seconds in a real run finishes in
milliseconds in a fast one — and an unguarded film would cut a collapse, a morph or a blast
one frame in, leaving the particles chasing a target that just changed again.
`ACT_MIN_SECONDS` gives every act a floor: neither the autopilot nor a tool may replace it
before that time has passed. Requests that arrive inside the floor are remembered and
coalesced (a collapse is queued, a blast is owed) and play once the current act is done, so a
fast tool still gets its full collapse → detonation pair instead of a flicker. The floors also
cover the form morph (`REFORM` 3.4 s against a ~2 s morph), so a morph always settles.

Acts otherwise resolve on their own timers; `COLLAPSE` holds while a tool is running, and a
quiet app lets the field cool back to its baseline energy.

A run ending (`on_agent_end`) collapses everything into the horizon and holds for
`END_SECONDS` before the base fade starts.

## Interaction

The overlay ignores the mouse (like every other effect) but reads the global pointer:
moving it pushes particles aside with a swirl and bends space through a small masked lens,
and the push strength decays when the pointer stops.

## Budget

`StellarField.particle_counts()` picks the star, gas and mote counts. Mobile
(`OS.has_feature("mobile")`) gets about a quarter of the particles; the full pipeline still
runs. Bloom uses the screen-texture mip chain, so there is no separate downsample ping-pong.
