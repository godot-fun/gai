// The waterline is viewed from below. Samples diverge near the surface,
// giving the caustic web a vanishing plane and stretching shafts in depth.
vec3 submerged(vec3 sky, vec2 p, float t, float gas) {
	vec2 uv = p / vec2(1.0, extent.y);
	float h = max(0.0, uv.y + 0.5);
	float ripple = noise(vec2(uv.x * 17.0 - t * 0.53, 0.7 * t));
	vec2 pool = vec2(uv.x * 6.0, 0.863) / (0.089 + h * 3.09);
	float swell = turbulence(pool * vec2(0.27, 1.11) - 0.174 * t);
	float caustic = turbulence(pool * vec2(0.87, 2.13) + 2.1 * swell + 0.036 * t);
	float web = exp(-abs(caustic - 0.53) * 39.1);
	float glimmer = (0.096 + 0.71 * web + 0.16 * swell) * exp(-h * 12.7);
	vec2 ray = uv + vec2(-0.137 * mirror_x() - 0.064 * track(), 0.718);
	float u = ray.x / ray.y;
	float cells = noise(vec2(u * 9.1, 1.14 + 0.31 * t));
	float shafts = noise(vec2(u * 44.7 + 0.61 * cells, 0.23 * t));
	float focus = exp(-square(u) * 0.91);
	float beam = focus * (0.031 + 0.87 * square(cells) * square(shafts) + 0.36 * square(cells));
	float sunbeam = beam * (1.14 - h) * (0.59 + 0.54 * gas);
	vec3 cyan = mix(vec3(0.016, 0.77, 0.93), air.rgb, 0.29);
	vec3 light = mix(cyan, daystar.rgb, 0.34 * gas + 0.316 * square(cells));
	vec3 abyss = vec3(0.019, 0.071, 0.196) * (0.13 + 0.36 * gas);
	abyss += cyan * (0.073 + 0.16 * ripple) * square(1.0 - h);
	abyss += light * sunbeam + mix(cyan, vec3(0.62, 1.0, 0.98), swell) * glimmer;
	// The celestial body is still visible through the moving surface.
	return abyss * 0.78 + sky * (0.18 + 0.46 * exp(-h * 3.51));
}

vec3 woodland(vec3 sky, vec2 p, float t, float gas) {
	vec3 mist = mix(air.rgb, vec3(0.027, 0.73, 0.56), 0.59);
	vec3 light = sky * 0.81 + mist * (0.036 + 0.047 * gas);
	for (int i = 0; i < 4; i++) {
		float z = float(i) * 0.333;
		float x = p.x + traverse() * (0.32 + 0.47 * z) + 0.059 * z * sin(4.21 * p.y + z);
		float u = x * (6.21 - 2.14 * z) + 46.12 * z + 4.19 * voyage.z;
		float k = hash21(vec2(floor(u), z));
		float v = fract(u) - 0.5 - 0.127 * (k - 0.5);
		float d = abs(v + 0.021 * sin(11.11 * p.y + k * 41.0));
		float width = 0.027 + 0.086 * k + 0.097 * max(0.0, p.y);
		float color = (0.116 + 0.21 * k) * (1.1 - z);
		float bark = noise(vec2(v * 89.0, p.y * 5.0));
		float silhouette = 1.0 - smoothstep(width, width + 0.034, d);
		silhouette *= 0.44 + 0.56 * smoothstep(0.173, 0.58, abs(p.x));
		light = mix(light, mist * color * (0.16 + 0.39 * bark), silhouette);
		light += mist * exp(-abs(d - width) * 57.1) * color * 0.19;
	}
	vec2 ray = p - vec2(0.074 * mirror_x(), -0.74 * extent.y);
	float beam = noise(vec2(ray.x / ray.y * 16.0, 0.087 * t));
	light += mix(daystar.rgb, mist, 0.52) * square(beam) * (0.5 + gas) * 0.071;
	return light * (1.0 - 0.81 * smoothstep(0.06, 0.36, p.y));
}
