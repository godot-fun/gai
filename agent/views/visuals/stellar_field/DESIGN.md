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

Every `add` above has an `_ink` twin with the same body for the light theme — see **Light theme**.

`sf_common.gdshaderinc` holds the hashing, value noise, rotation and star palette shared by
all of them.

## Light theme

Additive light is invisible on white chat — adding light to white leaves white — so every
additive layer ships two variants that compile the **same** body and differ only in
`render_mode` and the `SF_INK` define:

| Layer | Dark | Light |
|---|---|---|
| backdrop | `sf_backdrop.gdshader` (`blend_add`) | `sf_backdrop_ink.gdshader` (`blend_mix`) |
| particles | `sf_particle.gdshader` (`blend_add`) | `sf_particle_ink.gdshader` (`blend_mix`) |
| cinema light | `sf_light.gdshader` (`blend_add`) | `sf_light_ink.gdshader` (`blend_mix`) |

What changes under `SF_INK`:

- Brightness is spent as **alpha** over a dark hue instead of being summed into the colour, with
  a per-layer gain (`layer == 2` is far dimmer when it was authored as light) and the dots keep
  the same screen size, so the composition — arms, knot, letters, disk — is unchanged.
- `sf_star_tint` has an ink palette beside the neon one: values in the 0.10–0.45 band, which is
  what reads as specks on paper instead of white-on-white ([VisualColor] makes the same point for
  `_draw` effects).
- The backdrop drops most of its band and keeps faint dust. A dark wash over white chat reads as
  a dirty screen, and the effect must never veil the interface.
- The cinema light drops bloom, flare and the white hit (a bloom would grey the whole frame) and
  keeps only the structures that still read as shapes: the photon ring, the hot rim and the
  detonation shockwave.
- The lens needs no variant: it is already `blend_mix` and composites only inside its disk, so on
  white the horizon reads as a dark disk with a bent rim.

`StellarField.on_theme_changed` swaps the shader on the existing materials when
[gdf] `theme_changed` fires, so the multimeshes are never rebuilt.

## No per-particle data

Nothing is uploaded per particle. `INSTANCE_ID` is hashed into per-particle seeds, and
the ten forms are generated procedurally from those seeds inside the vertex shader:

- `DUST` — the birth cloud, a lumpy shell.
- `GALAXY` — a two-arm density wave with an exponential disk haze and a dense bulge.
- `NEBULA` — a fractal shell, wide and soft.
- `HELIX` — a double helix with base pairs.
- `SINGULARITY` — a thin accretion disk with polar jets.
- `KNOT` — a trefoil ribbon: a tube around a (2, 3) torus-knot spine, so the outline reads as
  topology from any angle instead of as a cloud.
- `LATTICE` — a cut crystal: stars strung along the twelve edges of an octahedron with a smaller
  shell inside it. Hard edges and bright corners, the opposite of the organic forms.
- `RING` — a ringed star: a small dense core inside three razor-thin bands with clean lanes
  between them. The only form whose structure is gaps.
- `LOGO` — the GAI mark: G, A and I sampled along their strokes and standing in the XY plane, so
  the brand reads head-on as a signboard in space. A tenth of the stars are the haze behind it.
  Letters get stars in proportion to their stroke length (G 2.27, A 2.21, I 0.84), otherwise the
  single stroke of the I would be three times as bright as the A beside it. The differential
  rotation is cancelled by `form_weights[8]` and replaced with a slow yaw sway, because the full
  spin turns the letters edge-on within seconds; the shot is frontal for the same reason.
- `EMBLEM` — the app icon: the same wordmark at 58% inside two thin rings, so the name reads as a
  badge floating in space instead of as a line of text. The strokes live in `sf_gai_stroke` /
  `sf_gai_point`, shared with `LOGO`, so the brand is written down once; only the scale and the
  frame differ. It is the most literal "this frame is signed by GAI" moment, which is why the
  autopilot puts it right before the hole.

The generators are one function each in `sf_particle.gdshader`
(`vec3 sf_form_<name>(vec3 s, out float clump)`), and the weights arrive as
`uniform float form_weights[10]`. That array is the contract with `StellarFieldDirector`: slot
index is `enum Form` order, so a form is **appended** to the enum, to `FORM_COUNT` and to the
uniform size, never inserted. `StellarFieldTest` reads the shader source to keep the three in
sync. The CPU only pushes scalars: `form_weights`, `collapse`, `blast`, `spin`, `turbulence`,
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
so GALAXY is a wide 3/4 hero, NEBULA is a close wide-angle, HELIX is a dutch-angle close-up,
KNOT is a closer 3/4 that keeps the crossings apart, LATTICE is a tilted cage, RING looks down
far enough to show the lanes (edge-on it is just a line), LOGO is square on the mark, EMBLEM gets
the extra air a ring needs and SINGULARITY looks down on the disk. The autopilot order
alternates organic and engineered shapes and lands on the hole, which is where `COLLAPSE`
takes over. Channels are critically damped springs, so shots blend instead of cutting.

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
