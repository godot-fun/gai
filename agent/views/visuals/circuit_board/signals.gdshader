shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

void vertex() {
	vec4 center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	center.xy += VERTEX.xy * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * center;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float bloom = exp(-r * 5.6) * (1.0 - smoothstep(0.65, 1.0, r));
	float streak = exp(-abs(p.y) * 52.0 - abs(p.x) * 4.2);
	float core = 1.0 - smoothstep(0.035, 0.093, r);
	ALBEDO = COLOR.rgb + core * 0.70;
	ALPHA = COLOR.a * min(1.0, 1.4 * bloom + core + 0.36 * streak);
}
