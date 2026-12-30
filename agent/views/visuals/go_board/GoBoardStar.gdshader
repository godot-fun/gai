shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Cap the angular size as a near particle passes the camera.
varying float visibility;

uniform vec4 star_color : source_color = vec4(0.024, 0.714, 0.831, 0.8);
uniform float core_boost : hint_range(0.0, 3.0) = 1.6;
uniform float halo_strength : hint_range(0.0, 1.5) = 0.4;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0),
		MODEL_MATRIX[3]
	);
	float depth = -MODELVIEW_MATRIX[3].z;
	VERTEX.xy *= clamp(depth/1.48,0.0,1.0);
	visibility = smoothstep(0.12,1.65,depth);
}

void fragment() {
	float radius = length(UV - vec2(0.5)) * 2.0;
	float core = 1.0 - smoothstep(0.0, 0.32, radius);
	float halo = 1.0 - smoothstep(0.08, 1.0, radius);
	float alpha = (core * 0.98 + halo * halo_strength) * star_color.a;
	vec3 color = mix(star_color.rgb, star_color.rgb * core_boost, core * 0.45);
	ALBEDO = color;
	EMISSION = color * (0.35 + core * 1.2);
	ALPHA = alpha*visibility;
}
