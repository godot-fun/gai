# Neural Aurora

The same run can take the viewer from a spiral galaxy in glass to a pair of koi, a stained-glass forest, a city flooded with light and the interior of a growing crystal. The train first appears after half an hour. Later, a flock of small luminous butterflies briefly assembles into an animated image of something seen earlier in the run.

The effect runs above chat. Empty space stays transparent. Light surfaces receive colored ink and a pearl center. A local contrast estimate softens the effect near text and other sharp details.

## Preview

Open `res://agent/test/visual/neural_aurora/NeuralAuroraPreview.tscn` and press **F6**. This standalone scene drives the real effect with synthetic input. It starts with a fixed sequence for repeatable comparisons and runs continuously. It needs no agent account and never saves a visual preference.

| Key | Action |
| --- | --- |
| Space | Pause or resume |
| Left or Right | Visit the previous or next shot |
| M | Enter the first train scene |
| J | Dive into the first crystal |
| K | Find the first butterfly flock |
| D | Find the next spatial transition |
| E | Find the next shot that contains a previous scene |
| C | Revisit the current form with its next arrangement |
| W | Jump to the whale over the sea |
| B | Pause at the midpoint of this or the next crossing |
| Page Up or Page Down | Move back or forward by one hour on this route |
| End | Go to the 24-hour mark without changing the seed |
| R or Home | Shuffle a new run or restore the showcase seed |
| L | Toggle the preview theme |
| T or F | Simulate a successful search or a failed file read |
| Enter | Play the ending and start another run |
| Escape | Exit |

While paused, jumps land in the middle of a shot or crossing. In motion the three premiere shortcuts include the preceding transition. They replay the score up to the selected time so both the shot and its memories agree with normal playback. The preview uses seed `10158`. The agent supplies a fresh seed for each new run.

For a long-range comparison, press **Home** then **End**. At 24 hours a dragon is passing a lighthouse. An iris opens onto a flock that reconstructs an earlier lotus and its fireworks. The **End** shortcut also works after **R**, where the subjects will be different. Jumps simulate the score without rendering intervening frames.

From the repository root, this command jumps to the butterfly flock and plays through the next return to the aurora.

```powershell
godot --path . res://agent/test/visual/neural_aurora/NeuralAuroraPreview.tscn -- --flock --once
```

Choose one starting point after `--` from `--train`, `--fractal`, `--flock`, `--day` (24 hours), `--encounters` (second cycle) or `--whale`. Add `--light` for a light background. To exercise the shared event bridge, choose **Space → Neural Aurora** in `res://agent/test/visual/VisualEffectPreview.tscn`.

## Evolution

`AuroraScore.gd` plans the current shot and its destination together. Each shot carries a subject, setting, pose, guest, camera, sky, terrain, weather, palette, variation, random seed, arrival and hold. The clock advances with active animation time. The first aurora holds for 3.25 seconds. The train and crystal each stay for 11 seconds and the flock for 12.

Seventeen subjects are available at launch. Sixteen more join on the first crossing at or after their time below. If a crossing is already in progress the premiere waits for the next one. An unlocked subject joins the regular selection on the next shuffle. An early glimpse through a shared setting is ruled out by checking the unlocked list.

| Active time | New subject | Active time | New subject |
| --- | --- | --- | --- |
| 00:43 | City | 16:18 | Binary system |
| 01:32 | Stag | 18:52 | Arcades |
| 02:55 | Floating islands | 21:20 | Tundra |
| 04:44 | Astronomical clock | 24:10 | Reef |
| 06:37 | Dunes | 27:00 | Rift |
| 09:05 | Nautilus | 30:00 | Train |
| 11:15 | Galleon | 31:07 | Crystal |
| 13:30 | Grove | 33:15 | Butterfly flock |

Each cycle visits all available subjects once. It starts with an aurora and can grow as premieres arrive. The sequence favors changes of silhouette, sky and weather. The last 512 planned triples of **subject, sky and weather** are excluded from selection, including across shuffle boundaries. Two different tints, seeds or cameras alone cannot satisfy this rule. A bounded walk through the 64 sky and weather combinations resolves collisions. Subjects can recur with a new arrangement, and the rolling window allows older combinations to return eventually.

The original sculptures share a glass lens and 24,000 moving grains.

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

`AuroraLife` adds the folding fan of a peacock, an articulated stag, the flexing fins of a manta, a flower and a nautilus. `AuroraObservatory` builds the clock, rosette, binary system and rift. Moving shores host pagodas, cities, lighthouses, islands, arcades, dunes, tundra, groves and reefs. A galleon, airship or train can travel through another setting. The crystal is a ray-marched, recursively folded solid. Its camera changes distance and angle as it moves from an exterior view to individual facets.

### Handoffs

Local clocks advance on both sides of a handoff. The incoming shot keeps its seed, geometry and elapsed time when it takes over. Fractional frame time carries across boundaries. The two transition mechanisms share the same score.

- **Particle paths** draw a whirl, rush, helix, infinity curve, snowflake, orrery, wave, fold, cascade or flock. Each gesture draws from 64 combinations of geometry and order before its path bag refills. Alternate figures include an hourglass, trefoil, dandelion and rotating tesseract. Geometry and symmetry are driven by `path_id`.
- **Spatial transitions** reveal a live second view through an iris, tide, prisms, paper fan, veins, bubbles, eclipse or louvres. All eight doors are used before their bag refills. Their spacing is usually two to five shots, with occasional consecutive doors. The seam blends emitted light and preserves transparency. Each door reaches the exact incoming view before the clocks change hands.

## Later visits

Each subject cycles through eight stagings in a shuffled order. Its first appearance uses its own setting. When a pose returns, its camera switches sides. Later visits can share locations or bring a second performer with a separate pose and clock. Guests rotate independently of the camera. A host avoids both its previous guest and the guest from the preceding shot. The grove and reef are inhabited on their first appearance.

| Visitor | Interaction |
| --- | --- |
| Whale | The fins and flukes follow a travelling bend in the spine. The moon sinks towards the shore and the sky dims on approach. The whale can also swim over the planet or under the jellyfish. |
| Butterflies | Nine butterflies lift off the tree, flower, phoenix or larger butterfly. Their smaller wings beat at different rates. |
| Shoal | Two schools of twenty follow curved paths around the flower, koi or jellyfish. The head turns along the tangent. |
| Lanterns | Near and far paper lanterns climb at different speeds. In the seascape they lift off the far shore and cast moving reflections. |
| Cranes | Six cranes open a corridor above the phoenix. Elsewhere a V formation crosses the tree, dragon or seascape. |
| Comets | Seven nuclei skirt the planet, phoenix or dragon. The plasma and dust tails sample earlier positions on the same arc. |

### A scene within a scene

The score retains up to 72 previous shot descriptions in memory. They contain visual parameters only. The most recent five shots, the same subject, the last subject recalled by the host, and the five most recent recalled subjects are excluded. The first recall becomes eligible after 69–112 seconds. Each recall sets the next eligibility time 19–48 seconds ahead. The interval shrinks to 74% of that range after half an hour. The score waits for a suitable host at or after that time. The flock can initiate its own recall.

When the host is ready, a second camera animates an earlier composition inside a moon, beneath a reflection, on a sail or vehicle, in orbit, or on the faces of a gemstone. During the flock scene, 32,768 individually moving insects sample cells of this animated image in the vertex shader. They converge in depth, hold the moving silhouette briefly, then peel off along another spatial path. No CPU readback is needed during playback.

`imprint_times()` gives each cell an arrival and a departure time. The swarm and the optical pass use the same moving fronts. A perspective correction aligns wings at different depths only while in formation. The closest butterflies continue flying. The illuminated edges fade at the same bounds as the flock in panoramic and tall windows.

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

`AuroraField.gd` owns the display, caption and a primary `AuroraStage`. It creates a second stage on demand as a child of the first, so Godot renders the sampled view before its consumer. A memory and a transition never need the second stage at the same time. The second stage requests one draw per active frame and stays idle between uses. Neither of its roles recursively opens another view. The two cameras share immutable quad meshes and the two large fixed-size swarms. Materials and batches that change their visible instance count belong to each camera separately.

Each stage draws only the active planes and batches. `AuroraScenery.gd` selects the environment, poses, palette, camera motion, partners and weather. Coordinates use the short side of the canvas as their unit. In tall windows a pair can be staggered vertically. A shared projection keeps the track under the wheels and reflections aligned with the moving shore.

1. `AuroraFlow.gdshader` projects three folded sheets, a tool comet and up to two sets of parametric patches. `AuroraForms.gdshaderinc` dispatches to the individual form modules. Patches, outbound grains and arriving grains all use a single call site for the parametric surface. This limits code duplication in the OpenGL driver. A patch that has fully dissolved needs no draw. The tree uses five strips per patch, with a zero-power gap between paths.
2. The dust batch samples those same surfaces. Instance IDs supply stable seeds for speed, focus, scattering and brightness. `AuroraCrossing.gdshaderinc` defines the intermediate paths. The instance transforms remain fixed throughout a run. `AuroraFigures.gdshaderinc` defines the second set of spatial figures.
3. `AuroraVisitors.gdshader` draws a separate batch of up to 40 smaller patches into the same light buffer. The visitor batch has zero visible instances while the host is alone and in the middle of crossings. A whale can obscure the light behind its body while its filaments remain additive.
4. `NeuralAurora.gdshader` samples the isolated light buffer at several mip levels for glow and glass reflections. `AuroraCommon.gdshaderinc` shares the lens radius, spiral equations, projection helpers and tool path. The miniature galaxy and its released stars agree on the same arm angles and inclination.
5. `AuroraOverlay.gdshader` composites the result over the application with premultiplied alpha. A local contrast estimate attenuates the light around text and other sharp details. The underlying page is sampled on the GPU and stays there.
6. A small viewport renders a normal themed `Label` once when its text, size or color changes. For a short name the overlay compares three baselines inside the glass and picks a clearer line when there is one. A wide name goes above the orbit and can be ellipsized. The contrast estimate cannot guarantee free space on a densely printed page.

The light buffer follows the viewport up to 8,294,400 pixels and 8,192 pixels per edge, with one scale factor for both axes. Hiding the effect stops both stages and shrinks their light buffers to 2 × 2 pixels. The main costs are shading the visible folds, the two full-area passes and mip generation. The buffers require a real graphics backend for visual checks.

## Verification

Run from the repository root. The app's WebServer initializer expects a local `web/.env` even in test scenes. On an unconfigured checkout use the repository's `web/.env.example` as the template. Preserve any existing configuration.

```powershell
godot --headless --path . res://agent/test/visual/unit/VisualUnitTest.tscn
godot --headless --path . res://agent/test/visual/neural_aurora/NeuralAuroraIntegration.tscn
```

The unit scene checks 720 successive shots per seed for 32 seeds, including both ends of the rolling window. It also checks guest rotation, archive exclusions, camera changes, independent shuffle bags, patch budgets, shader constants, timing at 30/60/120 Hz, queued tools and interrupted endings.

A separate seek test compares the 24-hour mark with 24 one-hour steps. It verifies the iris, the flock, and the identity of the archived lotus used in the showcase.

The integration scene uses transient runtimes and synthetic events. It checks the first comet, concurrent calls, captions, restarts, buffer suspension and 240 successive shots of the showcase. It alternates landscape and portrait. On a graphics backend it reads the rendered light, checks all eight door handoffs and every particle midpoint for a seam, then compares draws with individual foregrounds, partners, visitors or memory layers hidden. Comparing premultiplied RGB keeps a bright background from masking a missing layer.

For a rendered check, omit `--headless` from the integration command. Inspect both themes, compact and high-resolution windows, tool labels over existing text and the final fade.
