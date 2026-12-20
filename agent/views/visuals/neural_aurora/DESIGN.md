# Neural Aurora

A spiral galaxy in glass becomes a pearl between two fish, the heart of a phoenix, a ringed planet or a moon above a boat. The same 24,000 grains of light travel from one moving silhouette to the next. At the end they gather in the lens and burst into a final spiral.

The effect runs above chat. Empty space stays transparent. Light surfaces receive colored ink and a pearl center. A local contrast estimate softens the effect near text and other sharp details.

## Preview

Open `res://agent/test/visual/neural_aurora/NeuralAuroraPreview.tscn` and press **F6**. This standalone scene drives the real effect with synthetic input. It starts with a fixed sequence for repeatable comparisons and runs continuously. It needs no agent account and never saves a visual preference.

| Key | Action |
| --- | --- |
| Space | Pause or resume |
| Right | Jump to the next form, even while paused |
| C | Revisit the current form with its next arrangement |
| W | Jump to the whale over the sea |
| B | Pause at the midpoint of this or the next crossing |
| R | Start with a new order |
| L | Toggle the preview theme |
| T or F | Simulate a successful search or a failed file read |
| Enter | Play the ending and start another run |
| Escape | Exit |

While paused, jumps land in the middle of a scene. During playback they show its arrival. Add `-- --once` to stop after the next return to the aurora. Additional flags after `--` include `--light` for a light background, `--encounters` to start at the second cycle and `--whale` to start over the moonlit sea. To exercise the shared event bridge, choose **Space → Neural Aurora** in `res://agent/test/visual/VisualEffectPreview.tscn`.

## Evolution

`AuroraScore.gd` keeps two independent shuffled lists. Each cycle shows all ten forms. Every set of six handoffs uses all six motions, and two adjacent handoffs never use the same motion. The first change begins after 3.25 seconds. Later forms have 4.0–6.2 seconds of clear viewing time followed by a 2.65–4.09 second handoff. The clock advances throughout a run, including quiet intervals without tokens or tools.

| Form | Motion |
| --- | --- |
| Aurora | Folded sheets roll through one another around the glass. Later visits add an expanding shell and twin jets. |
| Butterfly | Four wings and streamers follow a shared hinge. The tips trail each stroke. |
| Lotus | Three whorls of twelve translucent petals open at different rates. |
| Koi | Fins, scales and barbels follow two curved spines in opposite parts of the orbit. |
| Jellyfish | A contracting bell pulls the veil and tentacles behind it. Wide windows reveal two companions. |
| Tree | Branches with common ancestors follow the same path until they fork. Flowers open, shed sparks and sway. |
| Planet | The sun rises over a rotating world. Its ring plane controls occlusion and the shadows on both the rings and the globe. |
| Phoenix | The shoulders lead the wrists and thirty flight feathers. Nine tail plumes follow the ascent. |
| Dragon | A travelling bend moves the spine, scales, ridge and claws. The whiskers follow the head as it chases the pearl. |
| Horizon | A small boat sails past layered ridges. The moon rises and water reflects the moving sky above the shore. |

A four-component vector carries each form's ID, local seconds, variation and patch count. During a handoff, both the departing and arriving forms keep moving. Each grain interpolates between points on those two surfaces, passing through a whirl, a radial rush, a double helix, an infinity loop, a snow crystal or three inclined orbits. The incoming clock and variation survive the handoff unchanged. Fractional frame time carries across boundaries.

## Later visits

After the first cycle the other nine forms welcome visitors. Each host rotates through two or three arrangements. The order changes with each shuffle. The score separates adjacent appearances of the same visitor and changes the first silhouette after each return to the aurora. A visit begins when the main form arrives and is over before the next crossing reaches its midpoint.

| Visitor | Interaction |
| --- | --- |
| Whale | The fins and flukes follow a travelling bend in the spine. The moon sinks towards the shore and the sky dims on approach. The whale can also swim over the planet or under the jellyfish. |
| Butterflies | Nine butterflies lift off the tree, flower, phoenix or larger butterfly. Their smaller wings beat at different rates. |
| Shoal | Two schools of twenty follow curved paths around the flower, koi or jellyfish. The head turns along the tangent. |
| Lanterns | Near and far paper lanterns climb at different speeds. In the seascape they lift off the far shore and cast moving reflections. |
| Cranes | Six cranes open a corridor above the phoenix. Elsewhere a V formation crosses the tree, dragon or seascape. |
| Comets | Seven nuclei skirt the planet, phoenix or dragon. The plasma and dust tails sample earlier positions on the same arc. |

On alternate cycles, four of the motions resolve into a new set of figures. The double helix becomes an hourglass, the infinity loop becomes a trefoil knot, the snowflake becomes a dandelion and the inclined orbits become a rotating tesseract. The whirl and the radial rush retain their direct paths.

## Agent events

| Input | Motion |
| --- | --- |
| Agent starts | The rim lights up first. Light propagates from the core down the length of each sheet. |
| Turn starts | The signed flow decelerates, crosses zero and reverses. |
| Reasoning streams | The aurora widens. Fine strands and stars across the other forms brighten. |
| Content streams | A gold crest travels outward across the folds. A cooldown spaces the crests 0.84 seconds apart. |
| Message or turn finishes | The fine texture relaxes while the sheets keep moving. |
| Tool starts | A comet leaves the glass along a tangent. A stable hash of the tool name determines which edge it approaches. |
| Tool succeeds | The comet comes home and an emerald pulse follows the folds inward. |
| Tool fails | The glass flashes red and groups of sparks break away at different speeds. |
| Last session stops | Outstanding results play, the current form and grains contract and the galaxy expands into the foreground. A user stop skips the outstanding tools. An error adds a burst at the start of the contraction. |

## Timing and sessions

`NeuralAurora.gd` receives lifecycle callbacks from `VisualControl`. No child registers agent event handlers. A fresh run seeds a local generator with the session ID and start time. Changing chats, starting another turn and resuming an early contraction leave the current choreography in place. Elapsed age drives the opening, the large folding cycle and the twinkle. The integral of signed velocity drives stream transport. Integrating the exponential velocity analytically keeps turn reversals consistent across frame rates.

Each queued call carries its session, call ID, tool name and eventual success or failure flag. The queue releases tool content and images immediately. An early result waits for the full 1.05-second outward flight. A slow result leaves the comet at the edge. The 0.82-second result hold covers the 0.78-second spark flight. A detached session gives up its calls without disturbing another session with the same call ID.

A generation counter invalidates outstanding completion callbacks when a run restarts. Early contraction can unwind. After the flash a new run opens from the center. The two-second closing sequence becomes transparent before the shared fade ends.

## Rendering

`AuroraField.gd` owns the private render targets and preloads the shader sources. All positions use the short side of the canvas as their unit. Portrait layouts turn the composition to follow the long axis.

1. `AuroraFlow.gdshader` projects three folded sheets, a tool comet and up to two sets of parametric patches. `AuroraForms.gdshaderinc` dispatches to the individual form modules. A patch that has fully dissolved needs no draw. The tree uses five strips per patch, with a zero-power gap between paths.
2. The dust batch samples those same surfaces. Instance IDs supply stable seeds for speed, focus, scattering and brightness. `AuroraCrossing.gdshaderinc` defines the intermediate paths. The instance transforms remain fixed throughout a run. `AuroraFigures.gdshaderinc` defines the second set of spatial figures.
3. `AuroraVisitors.gdshader` draws a separate batch of up to 40 smaller patches into the same light buffer. This batch has zero visible instances during the first cycle and in the middle of crossings. A whale can obscure the light behind its body while its filaments remain additive.
4. `NeuralAurora.gdshader` samples the isolated light buffer at several mip levels for glow and glass reflections. `AuroraCommon.gdshaderinc` shares the lens radius, spiral equations, projection helpers and tool path. The miniature galaxy and its released stars agree on the same arm angles and inclination.
5. `AuroraOverlay.gdshader` composites the result over the application with premultiplied alpha. A local contrast estimate attenuates the light around text and other sharp details. The underlying page is sampled on the GPU and stays there.
6. A small viewport renders a normal themed `Label` once when its text, size or color changes. For a short name the overlay compares three baselines inside the glass and picks a clearer line when there is one. A wide name goes above the orbit and can be ellipsized. The contrast estimate cannot guarantee free space on a densely printed page.

The light buffer follows the viewport up to 8,294,400 pixels and 8,192 pixels per edge, with one scale factor for both axes. Hiding the effect suspends the stage and shrinks it to 2 × 2 pixels. The main costs are shading the visible folds, the two full-area passes and mip generation. The buffers require a real graphics backend for visual checks.

## Verification

Run from the repository root. The app's WebServer initializer expects a local `web/.env` even in test scenes. On an unconfigured checkout use the repository's `web/.env.example` as the template. Preserve any existing configuration.

```powershell
godot --headless --path . res://agent/test/visual/unit/VisualUnitTest.tscn
godot --headless --path . res://agent/test/visual/neural_aurora/NeuralAuroraIntegration.tscn
```

The unit tests cover deck coverage, handoff continuity, time steps, shader IDs, patch limits, early restarts and tool sequencing. The integration scene uses transient runtimes and synthetic events. It checks the first comet, portrait resizing, duplicate call IDs, long captions, three cycles and restart during contraction. With a graphics backend it also reads the stage at every form and handoff to check for light outside the core, and verifies the caption contains glyphs. Paired snapshots at the same time with and without visitors compare premultiplied RGB so a bright host cannot hide a missing visitor. The unit suite checks seven successive cycles for each of 128 seeds.

For a rendered check, omit `--headless` from the integration command. Inspect both themes, compact and high-resolution windows, tool labels over existing text and the final fade.
