shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 signal_color : source_color;
uniform float clock;
uniform float activity;
uniform float supply = 1.0;
varying float phase;
varying float height;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xz, vec2(0.031, 0.017));
	height = 0.5 + VERTEX.y;
	// An expanding magnetic envelope over each wound coil.
	VERTEX.xz *= 0.58 + 0.40 * sin(height * PI);
	VERTEX.y = height * (0.5 + activity * 0.5);
}

void fragment() {
	float travel = fract(clock * 0.62 + phase);
	float fade = (1.0 - smoothstep(0.04, 1.0, height)) * smoothstep(0.0, 0.12, height);
	float bands = abs(fract(height * 3.0 - travel + UV.x * 2.0) - 0.5);
	float coil = 1.0 - smoothstep(0.012, 0.045, bands);
	float pillar = pow(0.5 + 0.5 * cos(UV.x * TAU * 12.0 + phase), 16.0);
	ALBEDO = signal_color.rgb;
	ALPHA = supply * (0.13 + 0.12 * pillar + 0.70 * coil) * fade * (0.38 + activity * 0.52);
}
