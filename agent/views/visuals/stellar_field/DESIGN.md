# Stellar Field

Stellar Field began as a Godot port of the WebGL piece `space/god-mode`. One set of stars
assembles into a spiral galaxy, falls into an accretion disk and flies out in a shell.
The shell gathers into the next figure while the agent works.

## Preview

Open `res://agent/test/visual/stellar_field/StellarFieldPreview.tscn` and press F6.
This scene sends synthetic events directly to the effect. It leaves app preferences alone.
Press **G** for a 55-second tour. The first simulated tool call leads from the galaxy
through the disk and the explosion. The same stars then trace all remaining shapes
in sequence. The tour loops after the final spark fades.

| Key | Action |
| --- | --- |
| 1 through 9 | Hold the corresponding form below and keep its orbit moving |
| G | Start the full tour with direct transitions between the later shots |
| B | Simulate a two-second tool call and return to event playback |
| Enter | Play the ending, fade and restart |
| Space, period | Pause or resume, advance one frame while paused |
| S | Toggle quarter speed |
| T | Switch between the dark and light palettes for this preview |
| R, Escape | Restart or exit |

To check text contrast, theme changes and concurrent sessions, run
`res://agent/test/visual/VisualEffectPreview.tscn` and choose **Space → Stellar Field**.
Click again during the run to exercise overlapping sessions.

## Rendering

`StellarField.gd` sizes a transparent 2D `SubViewport` from the effect rect and its
canvas scale. A smaller nested viewport traces gas only when the shot needs it.
Both stop drawing when the control is hidden or too small to draw.

| Pass | Source | Purpose |
| --- | --- | --- |
| Volume | `sf_volume.gdshader`, `sf_gas.gdshaderinc` | Clip the camera ray against the active gas, then integrate light and extinction from front to back. A 48³ scalar noise texture is shared with the solar surface. |
| Sky | `sf_backdrop_body.gdshaderinc` | Distant stars and dust. Camera rays intersect the galactic plane using the same spiral and dust lanes as the resolved stars. |
| Stars, gas, motes | `sf_particle_body.gdshaderinc` | Three instanced layers with perspective, depth falloff, attenuation by dust, diffraction spikes and motion streaks. |
| Trails | `sf_trails.gdshaderinc` | Adjoining quads follow the orbits in 3D. One extra quad follows the leading star of each path. During a direct morph the curves follow individual stars between shapes. |
| Planets | `sf_planet.gdshader` | Two shaded spheres in the gaps of the rings. Surface bands, crescent lighting, wakes and shadows follow the same orbits. |
| Light | `sf_light_body.gdshaderinc` | Local glow, the sun, lensed plasma, polar jets, shock fronts and the final spark. Bloom samples only the field inside the viewport. |
| Lens | `sf_lens.gdshader` | Composites the viewport above the app. The horizon, shock wave and pointer bend only the field texture. The near disk crosses the shadow. A contrast mask uses fixed screen coordinates to keep text and controls in place. |

The volume stores the square root of each emission band in RGB and the fraction
of light absorbed along the ray in alpha. Four filtered samples reconstruct the same gas column for the sky
and individual stars. The camera and field resolution stay common to all projections,
including when the gas renders at a lower resolution.

Dark mode adds emission. In light mode the `_ink` wrappers define `SF_INK` and use mixed
pigments with alpha coverage. The centre of the black hole becomes reserved paper with an
indigo rim. The final pass uses premultiplied alpha in both modes. A theme switch reuses the
materials, meshes, particle identities and timeline.

## Forms

The number keys match the indices in `StellarFieldDirector.Form` and `form_weights`.

| Slot | Form | Geometry |
| --- | --- | --- |
| 0 | DUST | The opening shell, used only at birth |
| 1 | GALAXY | Two logarithmic arms, a warm bulge, star-forming knots and absorbing dust lanes |
| 2 | NEBULA | Two folded, open lobes of a stellar wind |
| 3 | HELIX | Two strands with 33 connecting rungs, framed upright on tall screens |
| 4 | SINGULARITY | An accretion disk, a photon ring, a returning arc and twin jets |
| 5 | KNOT | Seven filaments braided around a trefoil |
| 6 | LATTICE | Two nested octahedra with counter-rotating, translucent facets |
| 7 | RING | A convective sun with prominences, three grooved bands and two orbiting planets |
| 8 | LOGO | A particle wordmark with a moving glint |
| 9 | EMBLEM | The wordmark inside a pair of orbital scales |

Each instance keeps a stable address derived from `INSTANCE_ID`, layer and run seed.
A generator returns a 3D position and writes emissivity and temperature to its second
argument. A 2.15-second smoothstep blends the positions and colours. The orbital component
rotates through a bounded angle before the lettering is added, so the mark stays frontal
even across a full revolution. For a direct transition each star has a departure
time and a curved path. The outgoing and incoming weights still sum to one.
The birth cloud and the expanding shell have their own trajectories.

To add a form, append its enum value, shot and generator. Update `FORM_COUNT`, `FORM_ORDER`
and all three shader arrays to match the enum size. Add any continuous path to `sf_path`. The shared
projection and vortex keep its filaments registered with the star layer.

## Timing and interaction

`StellarFieldDirector.gd` owns the clock, form weights and camera. Each camera channel
uses the closed-form response of a critically damped spring. The shake is a brief impulse
at detonation. Every other camera move is continuous.

- **Birth, drift and spin.** The camera skims the near arm as the opening shell gathers into a galaxy. Stream chunks raise
  energy and spin. A cool reasoning wave or a warm content wave passes through the stars
  at most once every 1.55 seconds.
- **Collapse.** Tool calls are tracked per session and call ID. A fast call still gets
  3.2 seconds of infall. Overlapping calls share a disk until the last call finishes.
  Detaching a session releases its calls. A 10-second watchdog handles a missing end event.
  An autonomous collapse lasts four seconds. A separate damped camera channel
  approaches the photon ring while each star spirals inward at its own rate.
- **Detonate and reform.** The shadow contracts, a pair of shock fronts expands and
  matter moves into a shell. The director starts the next morph behind the shell
  and holds the camera on the front until reform. The returning stars draw their
  new paths in stages. A new tool during the blast waits through the minimum
  3.4 seconds of reform.
- **Finish.** The last orbit contracts to a spark over 2.8 seconds before the standard
  0.6-second fade. If the end event arrives during release, the final orbit starts
  at the current apparent radius. A new run resets camera, tool and pointer state.

Pointer events pass through to the chat. The overlay samples motion relative to the
shorter side of the viewport. Its local vortex and lens relax when the pointer stops.

## Budget and verification

| Target | Stars | Gas sprites | Motes | Field pixel budget | Volume pixel budget | Steps per ray |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Desktop | 56,000 | 4,600 | 96 | 3840 × 2160 | 960 × 540 | 48 |
| Mobile | 16,000 | 1,600 | 46 | 1280 × 800 | 336 × 189 | 24 |

Pixel budgets preserve the viewport aspect ratio. The gas layer is also limited
to 72% of the field's linear dimensions. Both profiles use up to 40 trails of 192
segments and one leading quad per trail. The smaller particle set distributes its
light across larger and brighter points. The particle vertex shader writes viewport
coordinates directly. Each mesh uses the viewport as its culling bounds and skips
per-instance transforms. Only uniforms and layer visibility change per frame.

Run the focused tests and the shared visual contracts from the repository root.

```powershell
godot --headless --path . res://agent/test/visual/stellar_field/StellarFieldTest.tscn
godot --headless --path . res://agent/test/visual/unit/VisualUnitTest.tscn
```

Run the focused scene once more with a rendering driver for the pixel test.
It compares the centre of the galaxy with an unobstructed foreground stroke at
the same position, in both themes. The headless run skips GPU readback.

```powershell
godot --path . res://agent/test/visual/stellar_field/StellarFieldTest.tscn
```
