// The polar outflow is sampled in the curved ray's plane of closest approach
// to the spin axis. This preserves disk occlusion and secondary lensed images
// without marching a second volume or resolving a hairline jet with RK4 steps.
uniform float u_age = -2.0;
uniform float u_strength = 1.0;

float bell(float x) {
	return exp(-x * x);
}

float eclipse() {
	return u_strength * smoothstep(-0.76, -0.22, u_age) * (1.0 - smoothstep(0.0, 0.52, u_age));
}

float outburst(float distance_rs) {
	float delay = u_age - distance_rs * 0.026;
	return u_strength * smoothstep(-0.05, 0.13, delay) * (1.0 - smoothstep(1.15, 2.9, delay));
}

// A bright front circulates along the critical curve. The two poles see
// it half a turn apart. The launch phase lags with height so each knot
// propagates out of the frame instead of brightening the whole jet at once.
float limb_phase(float clock) {
	return 0.64 * clock + 0.52 * sin(0.39 * clock) + 0.48;
}

vec3 limb_arc(vec2 impact, vec2 sensor, float radial, float pixel) {
	float angle = atan(impact.y, impact.x);
	float phase = limb_phase(u_disk_time);
	float delta = angle - phase;
	float head = bell(44.0 * sin(0.5 * delta));
	float arc = bell(2.9 * sin(0.5 * delta)) * (1.0 - smoothstep(0.0, 0.16, sin(delta)));
	float echo = bell(5.0 * cos(0.5 * delta));
	float width = max(0.011, pixel * 0.7);
	// Thin, broken filaments just outside the shadow. Periodic coordinates
	// keep the texture continuous when the path crosses the negative x axis.
	vec2 stream = vec2(angle * (6.0 / EH_TAU) - 0.27 * u_disk_time, radial * 2.7);
	float lod = clamp(log2(max(1.0, pixel * 160.0)), 0.0, 5.0);
	float noise = textureLod(noise_tex, stream, lod).r;
	float warp = 0.065 + 0.042 * sin(4.0 * angle - u_disk_time) + 0.095 * noise;
	float thread = bell((radial - warp) / width) * min(1.0, 0.021 / width);
	float glow = bell((radial - 0.105) * 7.5);
	float tail = (thread + 0.23 * glow) * (0.24 + 1.9 * arc + 0.86 * echo) * smoothstep(0.22, 0.69, noise);
	float bead = head * (2.6 * bell(radial / (width + 0.017)) + 0.38 * bell(radial * 11.0));
	vec2 offset = impact - u_critical * vec2(cos(phase), sin(phase));
	vec2 lens = vec2(dot(offset, vec2(sensor.x, -sensor.y)), dot(offset, sensor.yx));
	float spike = bell(lens.y / width) * exp(-abs(lens.x) * 2.9);
	spike += 0.46 * bell(lens.x / width) * exp(-abs(lens.y) * 6.0);
	bead += 0.85 * spike * min(1.0, 0.02 / width) * (1.0 - smoothstep(0.4, 0.65, abs(radial)));
	float rim = bell(radial / width) * (0.42 + 1.7 * arc + 0.84 * echo);
	vec3 tint = mix(vec3(1.0, 0.34, 0.041), vec3(0.16, 0.62, 1.0), 0.5 + 0.5 * cos(angle));
	return tint * (tail + rim + arc * 0.24 * glow) + mix(tint, vec3(1.0), 0.6) * bead;
}

vec3 polar_plasma(float offset, float height, float footprint) {
	float h = abs(height);
	float launch = smoothstep(1.52, 2.8, h) * (1.0 - smoothstep(3.9, 5.0, u_age));
	float pulse = outburst(h - 1.5);
	float width = 0.13 + 0.082 * h + 0.22 * exp(-abs(h - 2.0));
	float phase = 2.6 * log(1.0 + h) - 1.8 * u_time + sign(height) * 0.84;
	float q = offset / width - 0.28 * sin(phase);
	float flow = h * 0.11 - 0.61 * u_time;
	float lod = clamp(log2(max(1.0, footprint * 26.0 / width)), 0.0, 5.0);
	float mist = textureLod(noise_tex, vec2(q * 0.19, flow * 0.3), lod).r;
	vec2 wind = textureLod(noise_tex, vec2(q * 0.42, flow * 0.67 + 0.25 * sign(height)), lod).rg;
	float twist = h * 1.5 - u_time * 3.4 + 2.5 * wind.x;
	float coil = (0.4 + wind.y) * sin(twist);
	float drift = q + (wind.x - 0.5) * 0.4 + 0.11 * sin(phase * 3.0);
	float fine = textureLod(noise_tex, vec2(drift * 0.82 + coil * 0.24, flow), lod).r;
	float knots = 0.22 + 0.78 * bell(2.0 * sin(h * 1.1 - u_time * 4.1 + wind.x));
	float line = max(0.07, footprint / width);
	float core = bell(drift / line) * (0.07 / line) * (1.0 + 3.2 * knots);
	float braid = bell((drift - coil) / (line + 0.1)) * (0.1 + wind.y);
	float sheath = bell(q * 0.69) * (0.025 + 4.5 * pow(fine, 4.0)) * (0.12 + mist);
	float plume = bell(q * 0.43) * pow(mist, 4.0) * (0.5 + knots);
	vec3 tint = mix(vec3(0.36, 0.038, 0.96), vec3(0.005, 0.58, 1.0), mist);
	vec3 jet = tint * (plume + sheath) + vec3(0.24, 0.82, 1.0) * braid * fine;
	jet += vec3(0.78, 0.96, 1.0) * core;
	float pilot = 0.31 * exp(-max(h - 3.0, 0.0) * 0.49) * (1.0 - smoothstep(-0.72, -0.2, u_age));
	if (u_idle > 0.0) {
		float phase_lag = limb_phase(u_disk_time - max(h - 1.5, 0.0) * 0.16);
		float pole = sign(height) * sin(phase_lag);
		float surge = exp(9.0 * (pole - 1.0)) * u_idle;
		pilot *= 1.0 - 0.32 * u_idle;
		pilot += (0.25 + 0.86 * knots) * surge * exp(-max(h - 2.8, 0.0) * 0.32);
		// A short response propagates up both poles after the dense core falls in.
		float delay = u_capture_age - 1.164 - max(h - 1.5, 0.0) * 0.017;
		float answer = bell(delay * 21.0) * smoothstep(0.15, 1.0, u_idle);
		pilot += (0.54 + 0.85 * knots) * answer * exp(-max(h - 3.0, 0.0) * 0.31);
		jet += vec3(0.065, 0.52, 1.0) * (0.3 + 2.2 * wind.x) * plume * surge;
	}
	return jet * launch * (pilot + pulse * (1.06 + 1.8 * bell((h - 2.8) * 0.8)));
}

// Fine dust is evaluated in the direction of the escaping ray. Use a periodic
// longitude grid, filtering the faintest points where lens magnification changes fast.
vec3 ionized_dust(vec3 ray, float gap, float pix_ang, float pulse) {
	vec2 sky = eh_sky_uv(ray);
	vec2 cell = sky * vec2(672.0, 336.0);
	vec2 id = floor(cell);
	vec2 seed = eh_hash22(id);
	vec2 d = fract(cell) - (0.2 + seed * 0.6);
	float w = clamp(72.0 * pix_ang, 0.055, 0.25);
	float flux = eh_hash12(id + 7.1);
	float star = exp(-dot(d, d) / (w * w)) * pow(flux, 11.0) * min(1.0, 0.1 / w);
	star *= 1.0 - smoothstep(0.002, 0.005, pix_ang);
	vec3 starlight = mix(vec3(1.0, 0.48, 0.16), vec3(0.35, 0.7, 1.0), seed.y);
	vec2 uv = ray.xy * 0.48 + ray.z * 0.16;
	float lod = 2.5 * (1.0 - smoothstep(0.0, 1.45, gap));
	vec2 curl = textureLod(noise_tex, uv * 1.38, lod).rg - vec2(0.5, 0.32);
	vec2 wisps = textureLod(noise_tex, uv * 3.7 + curl * 0.23, lod).rg;
	float knots = textureLod(noise_tex, uv * 9.0 + wisps * 0.14, lod).b;
	float band = bell((ray.y - 0.46 * ray.x + 0.45 * curl.x) * 5.0);
	float cloud = band * pow(wisps.x, 2.5) * (0.25 + 3.6 * wisps.y * knots);
	vec3 nebula = mix(vec3(0.07, 0.31, 1.0), vec3(0.94, 0.17, 0.05), smoothstep(-0.18, 0.3, curl.x));
	vec3 dust = nebula * cloud * (0.07 + 0.32 * pulse);
	dust += starlight * star * (0.17 + 0.86 * band + 0.52 * pulse) * smoothstep(0.5, 2.8, gap);
	return dust;
}

// A wind bound to the apparent limb. Work in impact coordinates measured in
// Schwarzschild radii so the curved streamers follow the camera bank and zoom.
vec3 corona_wind(vec2 impact, float footprint) {
	float b = length(impact);
	float angle = atan(impact.y, impact.x);
	float latitude = impact.y / b;
	float radius = b - (3.94 + 0.46 * latitude + 0.19 * sin(angle * 3.0 + u_time * 0.56));
	float turns = angle / EH_TAU;
	float drift = u_disk_time * 0.014;
	float lod = clamp(log2(max(1.0, footprint * 23.0)), 0.0, 4.0);
	vec2 curl = textureLod(noise_tex, vec2(turns * 4.0 + drift, radius * 0.16 - drift), lod).rg;
	float stress = curl.x + 0.42 * curl.y;
	float lift = radius - stress * 0.67;
	vec2 sheet = vec2(turns * 7.0 + 2.0 * drift + 0.36 * lift, lift * 0.86 - drift);
	float sheet_noise = textureLod(noise_tex, sheet, lod).r;
	float threads = textureLod(noise_tex, sheet * vec2(2.0, 3.5) + curl * 0.12, lod).g;
	float lace = smoothstep(0.42, 0.83, sheet_noise) * (0.1 + 2.4 * threads);
	float mantle = exp(-abs(lift) * 1.65) * smoothstep(-1.9, -0.45, radius);
	float tuft = bell(lift * 0.8) * pow(stress, 3.0);
	float intensity = (0.12 * mantle + 0.18 * tuft) * lace;
	vec3 color = mix(vec3(1.0, 0.035, 0.009), vec3(1.0, 0.26, 0.055), smoothstep(0.3, 0.95, stress));
	float arc = 0.48 + 0.52 * sin(3.0 * angle - 2.4 * lift + u_disk_time * 0.36);
	return color * intensity * (0.25 + arc) * (0.7 + u_burst) * smoothstep(2.9, 3.45, b) * (1.0 - smoothstep(7.5, 9.0, b));
}
