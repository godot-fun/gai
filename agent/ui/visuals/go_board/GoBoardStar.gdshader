shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Soft additive point sprite matching Three.js PointsMaterial.

uniform vec4 star_color : source_color = vec4(0.024, 0.714, 0.831, 0.8);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	float radius = length(UV - vec2(0.5)) * 2.0;
	float core = 1.0 - smoothstep(0.0, 0.28, radius);
	float halo = 1.0 - smoothstep(0.05, 1.0, radius);
	float alpha = (core * 0.95 + halo * 0.35) * star_color.a;
	vec3 color = mix(star_color.rgb, vec3(1.0), core * 0.35);
	ALBEDO = color;
	EMISSION = color * (1.0 + core * 1.8);
	ALPHA = alpha;
}
