shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_current.gdshaderinc"

varying vec3 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float launch = smoothstep(0.035 + seed.z * 0.09, 0.50 + seed.y * 0.34, deployment);
	float scatter = sin(PI * launch);
	float a = TAU * seed.x + direction * motion.y * (0.24 + 0.32 * seed.y);
	a += direction * 1.5 * (1.0 - launch);
	vec3 p = orbit_position(a, seed.yz);
	float spread = sq(seed.w) * (1.0 - 0.79 * form.z) * (1.0 - 0.88 * form.w);
	p += (seed.yzw - 0.5) * spread * vec3(0.14, 0.14, 0.23);
	p *= launch * (1.0 + 0.64 * (1.0 - launch));
	bool leader = INSTANCE_ID < 2;
	if (leader) {
		a = direction * (motion.y * 0.62 - 0.31) + PI * float(INSTANCE_ID);
		p = orbit_position(a, vec2(0.0, 0.2)) * smoothstep(0.20, 0.86, deployment);
	}
	p = orbit_bounds(p);
	float crest = current_strength(a);
	float z = (MODEL_MATRIX * vec4(p, 1.0)).z;
	float front = smoothstep(-1.0, 1.0, z);
	float radius = mix(0.00064, 0.00228, seed.z) * (0.4 + crest + 0.68 * front + scatter);
	float size = radius * smoothstep(0.0, 0.23, launch);
	// Stretch along the launch spiral, returning to round motes on the rail.
	vec3 axis = vec3(cos(a), sin(a), 0.0);
	axis = normalize(axis - direction * launch * vec3(-axis.y, axis.x, 0.0));
	vec3 shape = VERTEX + axis * dot(VERTEX, axis) * 5.6 * scatter;
	float peak = sq(seed.y) * crest;
	vec3 white = light_theme ? primary.rgb * 0.52 : vec3(1.0);
	tint = mix(current_hue(a, seed.w), white, min(0.93, 0.78 * peak + 0.46 * scatter));
	tint *= (0.32 + 0.52 * front + 0.29 * crest + 0.24 * scatter);
	if (leader) {
		shape = VERTEX;
		size = 0.0106 * smoothstep(0.41, 0.76, deployment);
		tint = mix(direction > 0.0 ? signal_color.rgb : primary.rgb, white, 0.69 * front + 0.22);
	}
	VERTEX = p + shape * size;
}

void fragment() {
	ALBEDO = tint;
}
