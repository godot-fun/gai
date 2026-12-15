shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Keep the opaque joints and the very fine strands on the same exposure.
// The input is a premultiplied MSAA resolve. Output straight alpha so it
// can be painted alongside the two-dimensional compass strokes.
void fragment() {
	vec2 step_size = fwidth(UV)*0.25;
	vec4 ink = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		for (int j = 0; j < 4; j++) {
			vec2 sample_uv = UV+(vec2(float(i),float(j))-1.5)*step_size;
			ink += textureLod(TEXTURE,sample_uv,0.0);
		}
	}
	ink /= 16.0;
	vec3 tint = min(vec3(1.0),ink.rgb/max(0.001,ink.a));
	COLOR = vec4(tint, min(1.0,ink.a*1.19));
}
