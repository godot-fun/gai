float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0));
}

// Recessed tracks follow the curved approach to the crest. The raised
// lip catches the sun on one side and the other side is in shadow.
vec3 footprints(vec3 color, vec2 p, vec2 foot, float footprint) {
	vec2 v = foot - p;
	if (v.x < 0.06 || v.x > 1.77 || abs(v.y) > 1.72) {
		return color;
	}
	float index = floor(v.x / 0.112 + 0.5);
	float side = 2.0 * mod(index, 2.0) - 1.0;
	float x = 0.112 * index;
	float z = 0.49 * x + 0.026 * sin(x * 3.9) + 0.026 * side;
	vec2 d = v - vec2(x, z);
	vec2 along = normalize(vec2(1.0, 0.49 + 0.10 * cos(x * 3.9) + side * 0.12));
	vec2 q = vec2(dot(d, along), dot(d, vec2(-along.y, along.x)));
	q /= vec2(0.033 + footprint * 0.64, 0.015 + footprint * 0.64);
	float heel = exp(-dot(q, q));
	q.y += 1.02;
	float edge = exp(-dot(q, q));
	float fade = (1.0 - smoothstep(0.52, 1.66, x)) * (1.0 - smoothstep(0.012, 0.044, footprint));
	// The flash travels along individual steps before it reaches the dune.
	float arrival = wave_age(foot - vec2(x, z));
	float echo = bell((arrival - FIRST_WAVE) * 7.2) + bell((arrival - RETURN_WAVE) * 6.9);
	vec3 light = mix(vec3(0.39, 0.82, 1.34), vec3(1.52, 0.77, 0.183), smoothstep(2.0, 17.5, phase));
	vec3 trace = light * echo * fade * (0.86 * heel + 0.49 * edge);
	return color * (1.0 - 0.39 * heel * fade) + vec3(0.147, 0.058, 0.021) * edge * fade + trace;
}

// Anchor the silhouette in world space and let the terrain occlude the feet.
vec3 pilgrim(vec3 color, vec3 origin, vec3 ray, vec2 foot, float size, float z, float t) {
	float d = foot.y - origin.z;
	vec2 local = origin.xy + d * ray.xy;
	if (d > z + 0.012 || abs(local.x - foot.x) > size * 3.7 || abs(local.y - 1.12) > 0.6) {
		return color;
	}
	vec2 q = (local - vec2(foot.x, height_at(foot))) / size;
	float aspect = render_size.x / render_size.y;
	float ratio = figure_scale(aspect);
	q.x *= ratio;
	float aa = 0.58 * LENS * vertical_scale(aspect) * d / (size * render_size.y);
	// The pose remains planted while the hem and both tails respond to
	// the same moving air as the sand.
	float flutter = sin(3.5 * t + q.y * 9.0);
	float wind = 0.76 + 0.37 * gust;
	vec2 head = vec2(-0.031, 0.827);
	vec2 face = head + rotate_plane(-0.395 * tide + 0.034 * sin(1.82 * elapsed)) * (q - head);
	float hood = length((face - vec2(-0.004, 0.899)) * vec2(1.02, 0.93)) - 0.097;
	hood = min(hood, segment(face, vec2(-0.048, 0.891), vec2(-0.112, 0.812)) - 0.059);
	hood = min(hood, segment(face, vec2(0.029, 0.946), vec2(0.076, 0.918)) - 0.036);
	float spread = clamp((0.785 - q.y) * 1.54, 0.0, 1.0);
	float bend = spread * spread * (0.226 + 0.043 * flutter) * wind;
	float fold = q.x + bend;
	float cape = abs(fold) - 0.105 - spread * (0.147 + 0.022 * sin(13.6 * q.y + 1.7 * t));
	cape = max(cape, q.y - 0.865 + 0.23 * q.x);
	float hem = 0.164 - 0.30 * q.x + 0.024 * sin(30.0 * fold - 3.0 * t) + 0.013 * sin(fold * 56.0 - t);
	cape = max(cape, hem - q.y);
	float boot_l = segment(q, vec2(-0.043, 0.31), vec2(-0.12, 0.008)) - 0.034;
	float boot_r = segment(q, vec2(0.018, 0.256), vec2(0.083, 0.014)) - 0.037;
	float legs = min(boot_l, boot_r);
	legs = min(legs, segment(q, vec2(0.07, 0.014), vec2(0.136, 0.009)) - 0.023);
	float staff = segment(q, vec2(0.228, -0.045), STAFF_TIP) - 0.014;
	staff = min(staff, length(q - vec2(0.305, 1.105)) - 0.02);
	float arm = segment(q, vec2(0.02, 0.738), vec2(0.159, 0.622)) - 0.059;
	arm = min(arm, segment(q, vec2(0.152, 0.616), vec2(0.264, 0.668)) - 0.04);
	float body = min(min(hood, cape), min(legs, min(arm, staff)));
	float x = max(0.0, -q.x);
	float wave = sin(10.0 * q.x + 3.86 * t);
	float tail = q.y - 0.818 + x * (0.21 - 0.135 * gust + 0.096 * wave) + 0.018 * sin(17.0 * q.x + 3.14 * t);
	float tip = x - 0.94 - 0.044 * sin(3.86 * t) - 0.104 * gust;
	float silk = max(abs(tail) - 0.043 + 0.029 * x, tip + tail * 1.7);
	float split = tail - 0.097 * x + 0.031 * x * sin(16.0 * q.x + 2.9 * t);
	silk = min(silk, max(abs(split) - 0.027 + 0.014 * x, tip + 0.103 - 1.9 * split));
	silk = max(silk, q.x - 0.036);
	vec3 dye = mix(vec3(0.44, 0.016, 0.025), vec3(1.23, 0.164, 0.014), 0.63 + 0.34 * wave);
	color = mix(color, dye, 1.0 - smoothstep(-aa, aa, silk));

	float folds = sin(31.0 * fold + 1.34 * sin(q.y * 7.1 + t * 2.4));
	float cloth = smoothstep(0.3, 0.98, folds) * smoothstep(0.14, 0.65, spread);
	vec3 coat = vec3(0.026, 0.022, 0.048) + vec3(0.132, 0.052, 0.021) * cloth;
	float edge = exp(-abs(body) / (0.008 + 0.24 * aa)) * smoothstep(-0.12, 0.118, q.x);
	coat += vec3(0.89, 0.392, 0.127) * edge;
	color = mix(color, coat, 1.0 - smoothstep(-aa, aa, body));
	// The staff marks the moment the travelling wave leaves the sand.
	float beacon = distance(q, STAFF_TIP);
	float spark = bell(beacon / (0.029 + aa)) + 0.52 * bell(beacon / 0.111) + 0.15 * bell(beacon / 0.29);
	float call =
	    bell((phase - FIRST_WAVE) * 2.5) + bell((phase - RETURN_WAVE) * 1.52) + 0.46 * bell((phase - 21.34) * 2.9);
	float ember = 0.36 * bell((phase - 22.5) * 0.64);
	float fire = call + 0.52 * tide + ember;
	vec3 gold = vec3(1.27, 0.731, 0.19);
	color += gold * fire * edge * bell(beacon * 2.11);
	return color + spark * gold * fire;
}
