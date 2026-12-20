// Reflect the live sky from the private light pass, including the boat.
// Compress distant ripples near the horizon and widen them towards the viewer.
vec3 water(vec4 cue, vec2 world, float radius, float px) {
	float depth = max(0.0, world.y - SHORE);
	float t = cue.y;
	float drift = log(1.0 + 9.71 * depth);
	vec2 surface = vec2(world.x / (0.034 + 0.19 * depth), drift * 47.2);
	float swell = turbulence(surface * vec2(0.36, 0.103) - vec2(0.31, 0.75) * t);
	float chop = noise(surface * vec2(1.16, 1.61) - vec2(0.43, 3.72) * t + swell * 1.7);
	float grain = noise(surface * 3.6 + vec2(0.71, -5.7) * t + chop * 1.51);
	float displacement = (chop - 0.5) * 0.71 + (swell - 0.5) + 0.24 * (grain - 0.5);
	vec2 sky = vec2(world.x, SHORE - depth * 1.18);
	sky += vec2(0.027 + depth * 0.61, 0.013 + 0.58 * depth) * vec2(swell - 0.5, displacement);
	vec2 uv = 0.5 + sky / extent;
	vec3 reflection = textureLod(strands, uv, 0.31).rgb * 1.74;
	reflection += textureLod(strands, uv, 2.6).rgb * 2.63;
	reflection += textureLod(strands, uv, 4.8).rgb * 1.72;
	vec3 amber = mix(vec3(1.0, 0.461, 0.126), daystar.rgb, scene_strength * 0.81);
	float r = length(sky - origin);
	float disk = 1.0 - smoothstep(radius - 0.013, radius, r);
	float trail = exp(-abs(sky.x - origin.x) / (0.018 + 0.163 * depth));
	float glint = 0.073 + 1.84 * smoothstep(0.621, 0.87, 0.63 * chop + 0.37 * grain);
	reflection += amber * (0.37 * disk + 1.68 * trail) * glint;
	float sparkle = smoothstep(0.53, 0.72, 0.44 * grain + 0.29 * chop + 0.27 * swell);
	reflection += vec3(0.13, 0.48, 0.978) * exp(-abs(sky.x) * 2.29) * (0.014 + 0.218 * sparkle);
	float wash = 0.31 + 0.52 * chop + 0.84 * sparkle;
	float far = 1.0 - smoothstep(0.108, 0.389, depth);
	reflection *= wash * far;
	reflection += amber * (0.24 + 0.67 * swell) * exp(-depth / max(px, 0.0024));
	reflection *= 1.0 - smoothstep(0.287, 0.873, abs(world.x));
	if (echo_kind == UNDERCURRENT) {
		reflection = beneath(reflection, world, depth, displacement, t);
	}
	return reflection;
}

vec3 moonrise(vec4 cue, vec2 world, float radius, float z, float px, vec3 incident) {
	vec2 p = world - origin;
	float d = length(p) - radius;
	vec3 peach = mix(vec3(1.0, 0.532, 0.271), jewel.rgb, scene_strength * 0.57);
	vec3 pale = vec3(1.0, 0.867, 0.631);
	float dusk = smoothstep(2.73, 6.81, cue.y);
	if (staging % 3 == 1) {
		dusk = 1.0 - dusk;
	} else if (staging % 3 == 2) {
		dusk *= 0.346 + 0.472 * cue.z;
	}
	vec3 sky = incident;
	if (d < px) {
		vec3 n = vec3(p / radius, z);
		vec2 s = n.xy * 4.16 + n.z * 0.63 + 4.1 * cue.z;
		float craters = turbulence(s + 0.79 * turbulence(s * 4.7));
		float fields = turbulence(s * 6.1 + craters);
		float day = dot(n, normalize(vec3(-0.83 * mirror_x(), -0.41, 0.87 - 1.61 * dusk)));
		vec3 stone = mix(vec3(0.11, 0.21, 0.61), pale, smoothstep(-0.097, 0.25, day));
		float luster = 0.33 * fields + 0.78 * smoothstep(0.14, 0.66, craters);
		vec3 moon = stone * (0.057 + 2.84 * smoothstep(-0.162, 0.26, day)) * luster;
		moon += mix(peach, vec3(0.068, 0.81, 1.0), dusk) * pow(1.0 - z, 3.0);
		sky = mix(incident, moon, 1.0 - smoothstep(-px, px, d));
	}
	sky += peach * (0.36 * exp(-abs(d) * 28.1) + 1.42 * exp(-abs(d) / max(px, 0.0018)));
	sky += mix(peach, vec3(0.101, 0.523, 1.0), dusk) * 0.32 * exp(-abs(world.y - SHORE) * 8.0 - abs(world.x) * 4.73);
	if (world.y >= SHORE - px) {
		sky = mix(sky, water(cue, world, radius, px), smoothstep(-px, px, world.y - SHORE));
	}
	return sky;
}
