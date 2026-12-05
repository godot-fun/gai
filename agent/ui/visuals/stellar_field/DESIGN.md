# STELLAR FIELD — a GPU particle universe over the app

Godot port of the WebGL piece `space/god-mode`. A universe of stars assembles out of a big
bang, spins up, collapses into a black hole, detonates and re-forms as a new shape while the
agent run streams, calls tools and finishes.

The name is the medium, not the story: it is a *field of stars* that behaves like a universe. It
has already been renamed twice in this repository (god mode → stellar field → ephemeris → back),
and every rename costs the `VisualControl.Type` entry, both locales, two test suites and this
document — so treat `Stellar Field` / 星野 as settled unless the effect's scope changes.

The effect covers the frame but **draws no background**: the universe is light over a dark page
and dark dust over a light one, and neither is opaque, so the buttons, the text and the chat
behind it stay visible and readable while the stars float in front. The single pass that
replaces pixels is the lens, and only inside the disk around the horizon.

## Layers

| Order | Node | Shader | Blend | What it paints |
|---|---|---|---|---|
| 1 | `ColorRect` sky | `sf_backdrop.gdshader` | add | Distant stars sampled along the view ray, a galactic band and its absorbing dust lanes. Light only, no gradient or vignette. |
| 2 | `MultiMeshInstance2D` stars | `sf_particle.gdshader` (layer 1) | add, over an ink pass | The universe: one quad per star. |
| 3 | `MultiMeshInstance2D` gas | `sf_particle.gdshader` (layer 2) | add, over an ink pass | Nebula gas riding the same forms, large and dim. |
| 4 | `MultiMeshInstance2D` motes | `sf_particle.gdshader` (layer 3) | add, over an ink pass | Out-of-focus dust next to the lens, bokeh discs. |
| 5 | `ColorRect` light | `sf_light.gdshader` | add | Bloom, photon ring, detonation shockwave, anamorphic streak, white hit. |
| 6 | `ColorRect` lens | `sf_lens.gdshader` | mix, masked | Gravitational lens, event horizon shadow, pointer micro-lens. Composited back only inside a soft disk around the hole. |

See **Any background, two passes** for the ink pass that runs under every particle layer.

`sf_common.gdshaderinc` holds the hashing, value noise, rotation and star palette shared by
all of them.

## Any background, two passes

Additive light is invisible on a white page — adding light to white leaves white — so the particle
layer is drawn **twice** on every frame: an ink pass and a glow pass over the same instances.

| Pass | Shader | Blend | Reads |
|---|---|---|---|
| ink (under) | `sf_particle_ink.gdshader` + `#define SF_INK` | mix | Near-black graphite dust: visible on a light page, all but gone on a dark one. |
| glow (over) | `sf_particle.gdshader` | add | The neon universe: visible on a dark page, nothing at all on white. |

Both consume `sf_particle_body.gdshaderinc`, so there is one implementation and no drift, and the
`MultiMesh` is shared: the second pass costs a draw call, not a second particle buffer. Nothing in
[StellarField] reads the theme, the accent or the background — on white the ink is what you see, on
black the glow is, in between both — so the effect never re-tints itself when the app changes
colour.

Under `SF_INK` the fragment spends brightness as **alpha** over the ink palette
(`COLOR = vec4(v_color.rgb, v_intensity * ink_gain * shape)`) with a per-layer gain, because the gas
is authored far dimmer than the stars. The palette in `sf_common.gdshaderinc` is deliberately
darker than any page: it has to read as dust on white and merely deepen the black on a dark page
instead of veiling it with a grey wash.

The backdrop and the cinema light (bloom, photon ring, flare) stay additive-only. They are pure
light with no structure to read, so they simply do nothing on a white page — no second shader, no
flag — while the lens keeps working everywhere: it is `blend_mix` and composites only inside its
disk, so the horizon reads as a dark disk on white and as a shadowed hole on black.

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
