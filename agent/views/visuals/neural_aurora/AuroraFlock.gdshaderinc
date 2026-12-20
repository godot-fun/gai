// Six cranes in a shallow V. The shoulder leads, then the wrist turns and
// individual primaries splay. The two legs trail the flight a little below the body.
vec2 crane(float part, vec2 uv, out vec3 hue, out float power) {
	float bird = floor(part / 6.0);
	float limb = mod(part, 6.0);
	float rank = floor((bird + 1.0) * 0.5);
	float row = mod(bird, 2.0) * 2.0 - 1.0;
	float seed = hash21(vec2(bird, 5.4 + act.z));
	float t = visit_time;
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float beat = (3.91 + 0.48 * seed) * t - 0.71 * bird + 0.36 * sin(seed + t * 1.1);
	vec3 ivory = vec3(1.0, 0.905, 0.643);
	vec3 ice = vec3(0.119, 0.745, 1.0);
	vec3 copper = vec3(1.0, 0.393, 0.058);
	vec3 p = vec3(0.0);
	power = 1.0;
	hue = ivory;
	if (limb < 1.0) {
		float breast = sqrt(max(0.0, sin(PI * u))) * (0.14 - 0.083 * u);
		p.xy = vec2(0.248 - 0.621 * u, breast * v + 0.049 * u * u);
		hue = mix(ivory, ice, 0.81 * u * u);
	} else if (limb < 2.0) {
		float lift = 0.081 + 0.047 * sin(beat - 1.33);
		float neck = smoothstep(0.0, 0.65, u);
		float crown = exp(-pow(abs(u - 0.714) * 13.2, 2.0));
		float width = 0.024 + 0.027 * crown + 0.038 * exp(-9.0 * u);
		width *= 1.0 - smoothstep(0.729, 1.0, u);
		p.xy = vec2(0.174 + 0.684 * u, -0.053 - lift * neck + width * v + 0.026 * sin(u * 7.8));
		hue = mix(ivory, copper, smoothstep(0.731, 0.86, u));
		hue = mix(hue, vec3(1.0, 0.04, 0.018), crown * (1.0 - smoothstep(-0.4, 0.12, v)));
	} else if (limb < 4.0) {
		float side = limb < 3.0 ? -1.0 : 1.0;
		float reach = 0.283 + 0.699 * sin(beat - 0.819 * u);
		float wrist = smoothstep(0.29, 1.0, u);
		float fan = 0.72 * u + 0.201 * wrist;
		float primary = fract(7.0 * uv.y);
		float fringe = (0.119 * abs(primary - 0.5) + 0.113 * v * v) * wrist;
		float width = 0.119 + 0.12 * sin(PI * u);
		p.x = 0.065 + width * v + 0.081 * sin(PI * u) - 0.318 * wrist;
		p.y = -fan * sin(reach) - 0.091 * (1.0 - v) * sin(PI * u);
		p.z = side * (fan - fringe) * cos(reach);
		p.y += fringe * sin(reach);
		p.yz = turn(0.48 + 0.23 * sin(t * 1.41 + seed)) * p.yz;
		hue = mix(ivory, ice, 0.87 * smoothstep(0.542, 0.911, u));
		power = (0.736 - side * 0.152) * (0.69 + 0.31 * smoothstep(0.0, 0.31, u));
	} else {
		float side = limb == 4.0 ? 1.0 : -1.0;
		p.xy = vec2(-0.19 - 0.673 * u, 0.021 + 0.057 * u + 0.031 * u * side + 0.012 * v);
		p.y += 0.038 * u * sin(beat - 1.13 * u);
		hue = mix(copper, ivory, u);
		power = 1.0 - 0.44 * u;
	}
	float width = min(1.0, extent.x * 0.61);
	float lead = -0.608 + 0.271 * t;
	float x = lead - rank * 0.192 + 0.041 * sin(1.53 * t + bird);
	float y = -0.26 - 0.036 * sin(t * 0.9 - rank * 0.33) + rank * row * 0.057;
	if (int(act.x) == TREE) {
		y += 0.341;
	}
	float size = (0.118 - 0.017 * rank + 0.019 * seed) * (0.56 + 0.44 * width);
	p.xy = turn(-0.136 * cos(t - rank * 0.38)) * p.xy;
	vec2 position = vec2(width * x, y + 0.017 * sin(beat - 0.19)) + size * p.xy;
	// Open a corridor above the phoenix. The smaller birds peel away in pairs.
	if (int(act.x) == PHOENIX) {
		float order = floor(bird * 0.5);
		float angle = 1.23 * t - 0.55 * order;
		vec2 flank = vec2(0.289 + 0.185 * order + 0.089 * sin(angle), -0.351 + 0.055 * order + 0.039 * cos(angle));
		position = vec2(width * flank.x, flank.y) + 0.899 * size * (turn(-0.327 * cos(angle)) * p.xy);
		position.x *= row;
	}
	position.x *= act.z > 0.5 ? 1.0 : -1.0;
	power *= 0.49 + 0.27 * seed;
	return position - origin;
}

vec3 crane_light(float part, vec2 uv, vec3 hue) {
	float limb = mod(part, 6.0);
	float u = uv.x;
	float v = uv.y;
	float edge = thread(min(v, 1.0 - v), 0.068);
	if (limb >= 2.0 && limb < 4.0) {
		float index = v * 7.0 + 0.81 * sin(PI * u) * v * (1.0 - v);
		float feathers = thread(sin(PI * index), 0.247);
		float film = 0.062 + 0.161 * pow(abs(cos(PI * index)), 4.0);
		float trim = thread(u - 0.964, 0.041) + 0.85 * edge;
		return hue * (film + 0.374 * feathers + trim) + vec3(1.0, 0.523, 0.156) * trim * 0.35;
	}
	float light = limb < 1.0 ? 0.42 + 0.51 * edge : 0.87;
	return hue * light;
}
