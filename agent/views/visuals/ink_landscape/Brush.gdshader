shader_type canvas_item;
render_mode unshaded;

#include "Paper.gdshaderinc"

void fragment() {
	// Several dabs can share a pixel on a wing or a coat. Keep those
	// layers from building back up over the text through repeated blending.
	float room = clear_paper(SCREEN_UV);
	COLOR.a *= room * smoothstep(0.12, 0.55, room) * (0.90 + 0.10 * grain(floor(FRAGCOORD.xy)));
}
