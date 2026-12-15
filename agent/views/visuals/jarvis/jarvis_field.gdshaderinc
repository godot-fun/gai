// Shared world-space motion keeps every connection welded to the surface of its node.
uniform vec4 primary : source_color = vec4(0.0, 1.0, 0.91, 1.0);
uniform vec4 secondary : source_color = vec4(0.0, 0.48, 1.0, 1.0);
uniform vec4 signal_color : source_color = vec4(1.0, 0.68, 0.18, 1.0);
uniform bool light_theme = false;
uniform float camera_distance;
uniform float deployment = 1.0;
// Elapsed time, integrated signal speed and agent activity.
uniform vec3 motion;
uniform vec4 wave;

float sq(float x) {
	return x * x;
}

float charge(vec3 site) {
	float travel = dot(normalize(site), wave.xyz) - 1.18 + wave.w * 2.65;
	return exp2(-48.0 * travel * travel);
}

vec3 site_position(vec3 site) {
	float inner = 1.0 - smoothstep(0.48, 0.8, length(site));
	float t = motion.x * 0.6 + inner * motion.y * 1.2;
	vec3 drift = sin(site.yzx * 7.1 + t + cos(site.zxy * 5.2 - t * 0.6));
	site += drift * mix(0.027, 0.015 + motion.z * 0.014, inner);
	float twist = inner * (0.35 * sin(motion.y * 0.75) + 0.28 * site.y);
	site.xz = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * site.xz;
	// The inner mesh unfolds first, followed by a slight twist in the outer mesh.
	float delay = mix(0.19 + 0.085 * site.y, 0.04, inner);
	float unfold = smoothstep(delay, 0.82 - inner * 0.24, deployment);
	float spin = 0.78 * (1.0 - unfold);
	site.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * site.xy;
	return site * (1.0 + charge(site) * 0.034) * max(unfold, 0.0001);
}

float growth_scale(float start) {
	return start == 0.0 ? 1.0 : smoothstep(0.0, 0.32, motion.x - start);
}

float depth_light(vec3 p) {
	return smoothstep(-0.85, 0.8, p.z / length(p));
}

// Retract passing sites into the core's aperture by changing their geometry.
float clearance(vec3 p) {
	float r = length(p.xy) / (1.0 - p.z / camera_distance);
	return smoothstep(0.162, 0.282, r);
}

vec3 site_tint(vec3 p, float seed) {
	float cool = clamp(0.44 - p.y * 0.38 + (seed - 0.5) * 0.62, 0.0, 1.0);
	return mix(primary.rgb, secondary.rgb, cool);
}

vec3 neuron_tint(vec3 p, float seed, float rank) {
	float gold = smoothstep(0.91, 0.96, seed) * smoothstep(0.3, 0.6, rank);
	return mix(site_tint(p, seed), signal_color.rgb, gold);
}
