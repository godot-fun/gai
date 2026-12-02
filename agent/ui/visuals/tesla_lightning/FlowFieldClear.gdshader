shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Replaces the whole trail buffer with transparent black. The buffer renders with
// CLEAR_MODE_NEVER so it survives between frames, which also means a reset has to paint over
// whatever the previous run left behind.

void fragment() {
	COLOR = vec4(0.0);
}
