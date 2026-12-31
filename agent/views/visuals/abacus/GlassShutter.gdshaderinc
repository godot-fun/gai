uniform sampler2D suspended : filter_linear, repeat_disable;
uniform sampler2D crystal : filter_linear, repeat_disable;
uniform sampler2D velocities : filter_nearest, repeat_disable;
uniform float broken;
uniform float flight;

// The geometry pass stamps each edge across its full exposure. Even
// empty pixels beside a moving tip now carry its projected velocity.
vec3 glass_motion(vec2 uv) {
	vec4 track = textureLod(velocities, uv, 0.0);
	return vec3((track.xy - 0.5) / 15.8, track.z / 88.0) * track.w;
}

vec4 expose_glass(vec2 p, vec2 field, float px) {
	vec4 rear = textureLod(suspended, p, 0.0);
	vec4 focused = vec4(0.0);
	if (flight > 0.0) {
		vec4 middle = textureLod(crystal, p, 0.0);
		focused = middle;
		vec3 motion = glass_motion(p);
		float reach = 0.5 * length(motion.xy) + motion.z;
		if (reach > px * 0.39) {
			float span = reach / px;
			int count = span > 21.0 ? 109 : (span > 8.0 ? 59 : (span > 3.4 ? 31 : 13));
			vec4 sum = vec4(0.0);
			float total = 0.0;
			for (int i = 0; i < count; i++) {
				// Stratify in time, sample the aperture with a low discrepancy disk.
				float a = 6.283185307 * fract(0.569840296 * float(i) + 0.47);
				float u = (float(i) + 0.5) / float(count) - 0.5;
				float r = sqrt(fract(0.754877666 * float(i) + 0.15));
				vec2 k = u * motion.xy + r * motion.z * vec2(cos(a), sin(a));
				vec4 s = textureLod(crystal, p + k / field, 0.0);
				float w = 1.0 - 1.65 * u * u;
				sum += vec4(s.rgb * s.rgb / max(0.005, s.a), s.a) * w;
				total += w;
			}
			sum /= total;
			sum.rgb = sqrt(max(sum.rgb * sum.a, vec3(0.0)));
			focused = mix(middle, sum, smoothstep(0.39, 1.32, reach / px));
		}
	}
	return focused + (1.0 - focused.a) * rear;
}
