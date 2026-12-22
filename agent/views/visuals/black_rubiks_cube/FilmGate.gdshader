shader_type canvas_item;
render_mode unshaded, blend_disabled;

// This canvas belongs to the transparent 3D target. The only image in it
// is the mechanism itself. Resolve the soft gate before compositing the UI.
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform float opening;

void fragment() {
	vec4 source = textureLod(frame, SCREEN_UV, 0.0);
	vec2 edge = abs(SCREEN_UV * 2.0 - 1.0);
	float r = mix(max(edge.x, edge.y), length(edge), 0.90 * opening);
	float fade = 1.0 - smoothstep(0.93 - 0.30 * opening, 0.997, r);
	COLOR = vec4(source.rgb, source.a * fade);
}
