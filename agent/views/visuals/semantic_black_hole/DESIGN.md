# Semantic Black Hole

The same characters that fall into the disk during a run reappear in the debris at the end. Copper marks the receding side, blue marks the approaching side, and the thin photon ring keeps the shadow legible as the disk tilts. A portrait window turns the composition along its long axis.

## Replay

Open [SemanticBlackHolePreview.tscn](../../../test/visual/semantic_black_hole/SemanticBlackHolePreview.tscn) and press F6. The 16-second loop sends sample events directly to the effect. It creates no session and invokes no tools.

| Key | Action |
| --- | --- |
| Space | Pause or resume |
| Period | Advance by 1/60 second while paused |
| R | Replay from formation |
| T | Toggle dark and light rendering for this preview |
| F | Finish the current run with an error |
| Esc | Exit the preview |

## What drives the image

[SemanticBlackHole.gd](SemanticBlackHole.gd) receives callbacks through `VisualEffect`. The parent `VisualControl` owns the shared overlay and decides when the last session has finished. Only the numeric envelopes, the tool name and the identifiers needed to match calls enter the effect. Glyphs come from a fixed character set. Chat entries contribute their length and never supply atlas text.

| Event | Motion |
| --- | --- |
| Agent or turn starts | A shadow forms and the inner disk gains energy. |
| New entry | Two staggered trains of symbols spiral in. Additional entries increase the density without rewinding the current stream. |
| Reasoning | The bright knots accelerate, the disk deepens and the surrounding gas brightens. |
| Content | A pair of wound polar jets rises over several frames. Chunks renew a 0.32-second hold so the jets can span gaps in the stream. |
| Tool starts | A stable hash of its name places a satellite in a quiet quadrant. The name and status reserve room for the longest translation. |
| Tool succeeds | A green packet follows the bridge for 1.15 seconds, stays on the ring for 0.22 seconds, then fades. Its brightness is independent of distance. |
| Tool fails | A red front disturbs the gas and deflects the grains. The foreground failure label holds for one second. |
| Last session ends | After formation and pending arrivals, the camera swings above the disk. A 2.3-second collapse, flare and expanding double shell release the glyphs. Errors tint the release red. |
| User stops | Skip the closing sequence and let the parent fade the overlay. |

The controller integrates angular velocity over each frame, including the exact integral of the exponential response to a new target. Changes in reasoning density therefore preserve the current orbital phase. The effect clock drives every shader, including the star twinkle and both jets. Pausing the preview freezes the clock.

An invocation is identified by session and call ID together. The most recent call owns the caption. Up to two earlier successful returns can finish their respective paths in the background. Detaching one session keeps the other sessions running. A new run increments a generation counter so a suspended ending cannot collapse its successor.

## Rendering

[BlackHoleField.gd](BlackHoleField.gd) builds a transparent 2D SubViewport with three draws. The short side of the effect is one unit. The field, satellite and badge all use the same local bounds. The private surface renders at the size of the control up to a 3840 × 2160 pixel budget and a maximum edge of 8192 pixels. Hiding the effect disables updates and reduces the target to 2 × 2.

1. [SemanticBlackHole.gdshader](SemanticBlackHole.gdshader) draws the disk, diffuse gas, photon ring and jets. [BlackHoleTransfer.gdshaderinc](BlackHoleTransfer.gdshaderinc) supplies the satellite, bridge and failure front.
2. [SemanticMatter.gdshader](SemanticMatter.gdshader) draws 26,112 instanced quads in a single MultiMesh. The vertex shader projects orbital grains, aligns streaks with their tangents and reuses the batch for the final explosion. Three groups of 512 grains carry the foreground packet and its two echoes.
3. [BlackHoleLight.gdshader](BlackHoleLight.gdshader) uses mip levels of the private emission buffer for bloom. It adds glints, the shadow and the final shell, then maps light to luminous colors on dark backgrounds or colored ink on light backgrounds.

[BlackHoleCommon.gdshaderinc](BlackHoleCommon.gdshaderinc) keeps the camera, transfer path and jet centrelines consistent across the three draws. The final TextureRect uses [BlackHoleComposite.gdshader](BlackHoleComposite.gdshader) to lower opacity around high-contrast page details. This last pass samples nearby screen colors on the GPU for contrast only. It leaves page geometry intact and keeps the page outside the emission buffer. The two-line annotation uses ordinary themed Godot labels.

### Bending light

The first instance builds a 512 × 385 lookup table by integrating the Schwarzschild null-orbit equation `u″ + u = 1.5u²`, where `u` is inverse radius in Schwarzschild units. Columns concentrate samples near critical impact. Rows span three half turns. The shader finds up to three crossings of the disk and attenuates the more distant images by the opacity of the nearer ones. This produces the far-side arch and its secondary image below the shadow.

The table derivatives determine how much of the disk falls inside a pixel. They control noise filtering and the widths of thin emission bands. Two overlapping shear intervals preserve directional flow without winding the texture indefinitely. Particle projection, emission colors, flare and jet shapes are artistic approximations. The ray table, noise tile, glyph atlas and immutable instance transforms are shared across runs.

## Verification

Run from the repository root with the project's Godot 4.8 executable.

```powershell
godot --headless --path . res://agent/test/visual/unit/VisualUnitTest.tscn
godot --headless --path . res://agent/test/visual/semantic_black_hole/SemanticBlackHoleIntegration.tscn
godot --path . res://agent/test/visual/semantic_black_hole/SemanticBlackHoleIntegration.tscn
```

The integration scene replays concurrent sessions through the actual event bridge, resizes the effect, interrupts two different ending states and checks that the hidden surface is released. With a graphics driver it also reads the private render target to check the dark center, both bright wings, a clear corner and full transparency after completion.
