// Sparking fragments in the observer's vicinity. Adjacent depth planes
// differ by a constant ratio. Refit the active range only after the outer
// plane has gone completely transparent, including during a backward scrub.
vec3 embers(vec3 eye, vec3 direction, float focal, vec3 gas) {
	float side = sign(eye.z);
	float depth = abs(eye.z);
	float gate = smoothstep(0.0013, 0.0054, depth) * (1.0 - smoothstep(1.04, 1.44, depth));
	if (gate <= 0.0) { return vec3(0.0); }
	vec3 light = vec3(0.0);
	vec3 delta = solar_axes(travel / sun_radius);
	vec2 ray = direction.xy / max(direction.z, 0.19);
	float per_pixel = FIELD_SCALE / (render_size.y * focal);
	float base = floor(log2(depth) * 5.0);
	float speed = 0.48 + 0.46 * smoothstep(-1.07, -0.19, core_time);
	for (int i = 0; i < 12; i++) {
		float index = base + (side < 0.0 ? -float(i) : float(i) + 1.0);
		float z = side * exp2(index * 0.2);
		float along = z - eye.z;
		float distance = along / abs(z);
		float far = side < 0.0 ? distance * 0.23 : distance * 1.33;
		float visible = smoothstep(0.021, 0.19, distance) * (1.0 - smoothstep(0.43, 0.79, far));
		if (visible <= 0.0) { continue; }
		float cell = abs(z) * (side < 0.0 ? 0.144 : 0.060);
		vec2 p = eye.xy + ray * along;
		float turning = 0.18 * sin(index * 9.41);
		float angle = core_time * turning + index * 2.92;
		mat2 bank = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		vec2 point = bank * p / cell + vec2(16.37, 8.91) * index;
		vec2 id = floor(point);
		float roll = hash21(id + 32.89);
		if (roll > 0.124) { continue; }
		vec2 uv = fract(point) - 0.5;
		uv -= 0.47 * (vec2(hash21(id + 4.3), hash21(id - 4.7)) - 0.5);
		float fire = hash21(id + 289.73);
		float size = 0.0067 + 0.014 * pow(fire, 5.0);
		float disk = (1.0 - smoothstep(0.07, 0.61, distance)) * 0.032;
		float pixel = along * per_pixel / cell;
		float footprint = sqrt(size * size + disk * disk + 0.51 * pixel * pixel);
		vec2 shift = delta.xy - ray * delta.z + vec2(-p.y, p.x) * (turning / 92.0);
		vec2 motion = bank * shift / cell;
		float stretch = min(0.19, speed * length(motion));
		vec2 axis = motion / max(1.0e-7, length(motion));
		float axial = dot(uv, axis);
		vec2 d = uv - axis * clamp(axial, -stretch, stretch);
		float radius = length(d) / footprint;
		float energy = size * size / (footprint * (footprint + stretch * 0.32));
		float beam = exp(-radius * radius) + 0.13 * exp(-radius * 0.51);
		beam *= 0.72 - 0.47 * clamp(axial / (stretch + footprint), -1.0, 1.0);
		float cold = smoothstep(-0.34, 0.52, gas.b - gas.r + hash21(id - 1.51) - 0.44);
		vec3 tint = mix(vec3(1.37, 0.41, 0.028), vec3(0.074, 0.53, 1.49), cold);
		tint += vec3(0.89, 0.91, 0.86) * pow(fire, 2.0);
		light += tint * visible * energy * beam * (0.31 + 4.61 * pow(hash21(id + 7.1), 3.0));
	}
	return gate * light;
}

// The lens follows the actual centre of the star as the flight banks.
// Integrate the light already scattered by intervening plasma so the rays
// are modulated by the moving ridges and cannot shine through a closed gap.
vec3 radial_light(vec2 uv, Flight view, vec3 eye) {
	float t = core_time;
	float gate = smoothstep(-12.22, -10.38, t) * (1.0 - smoothstep(-0.09, 0.0, t));
	if (gate <= 0.0) { return vec3(0.0); }
	vec2 centre = project_direction(view, -eye.xy / max(-eye.z, 0.00011));
	vec2 delta = uv - centre;
	vec2 d = delta * vec2(aspect, 1.0);
	float radius = length(d);
	float impact = smoothstep(-2.94, -2.34, t);
	vec3 light = vec3(0.0);
	float cover = 0.0;
	float hot = 0.0;
	float transmission = 1.0;
	for (int i = 0; i < 32; i++) {
		float u = (float(i) + 0.5) / 32.0;
		float along = 0.003 + u * u * 0.88;
		vec3 c = texture(nebula_tex, centre + delta * along).rgb;
		float energy = c.g * 0.85 + c.b * 0.37 + c.r * 0.24;
		float glow = smoothstep(0.48, 1.31, energy);
		float clear = smoothstep(0.048, 0.34, energy);
		light += c * (0.013 * glow + 0.0027) * transmission;
		transmission *= 0.868 + 0.131 * clear;
		cover += 1.0 - clear;
		hot += glow * (1.0 - smoothstep(0.0, 0.26, u));
	}
	float burst = smoothstep(0.19, 3.11, hot);
	float falloff = exp(-3.74 * radius - 0.048 * cover);
	float line = exp(-abs(d.y) * 239.0 - abs(d.x) * 4.1);
	float streak = exp(-abs(d.y) * 42.0 - abs(d.x) * 6.48);
	vec3 tint = mix(vec3(0.11, 0.53, 1.0), vec3(0.95, 0.78, 0.62), impact);
	vec3 shaft = tint * (0.31 * line + 0.064 * streak);
	float glint = 0.2 + 0.21 * smoothstep(-9.6, -8.0, t) + impact * 1.36;
	float flare = 0.34 + impact * 1.1;
	return gate * (light * falloff * flare + shaft * glint * burst);
}
