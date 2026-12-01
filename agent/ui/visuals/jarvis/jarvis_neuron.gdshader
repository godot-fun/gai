shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 base_color : source_color = vec4(0.0, 0.9, 1.0, 1.0);
uniform float pulse : hint_range(0.0, 2.0) = 1.0;
uniform float time_scale : hint_range(0.0, 4.0) = 1.0;

void vertex() {
	// Keep every neuron circular and facing the camera, independent of the 3D shell rotation.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	float radius = length(UV - vec2(0.5)) * 2.0;
	float core = 1.0 - smoothstep(0.25, 0.34, radius);
	float halo = (1.0 - smoothstep(0.18, 1.0, radius)) * (1.0 - core);
	float flicker = 0.9 + 0.1 * sin(TIME * 3.5 * time_scale + MODEL_MATRIX[3].x * 12.0 + MODEL_MATRIX[3].y * 7.0);
	float pulse_energy = mix(0.8, 1.25, clamp(pulse * flicker, 0.0, 1.0));
	float alpha = core + halo * 0.46 * pulse_energy;
	vec3 core_color = mix(base_color.rgb, vec3(1.0), 0.16);
	vec3 color = mix(base_color.rgb, core_color, core);
	ALBEDO = color;
	EMISSION = color * (core * 2.4 + halo * 0.7) * pulse_energy;
	ALPHA = alpha * base_color.a;
}
