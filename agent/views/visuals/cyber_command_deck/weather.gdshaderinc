// MODIS cloud density, Reto Stöckli / NASA GSFC, 2048 x 1024.
// https://science.nasa.gov/earth/earth-observatory/the-blue-marble-true-color-global-imagery-at-1km-resolution/
uniform sampler2D cloud_density : filter_linear_mipmap, repeat_enable;

// Altitudes are exaggerated to resolve the vertical profile on a small globe.
const float CLOUD_FLOOR = 1.002;
const float CLOUD_CEILING = 1.016;
const float CIRRUS = 1.021;
const float CLOUD_STEPS = 5.0;

vec3 weather_uv(vec3 point, float band) {
	vec3 local = transpose(orientation) * normalize(point);
	vec2 uv = geo_uv(local);
	float drift = elapsed * 0.0016;
	uv.x -= drift * (0.79 + 0.66 * band) + 0.008 * sin(local.y * 9.0 + elapsed * 0.14);
	uv.y += 0.003 * sin(local.x * 13.0 + elapsed * 0.24);
	// Advect the storm tracks with the prevailing wind. Deform in a
	// periodic domain so no seam follows the rotating date line.
	vec2 flow = vec2(uv.x * TAU * 7.0, uv.y * PI * 13.0);
	vec2 curl = vec2(sin(flow.y + drift * 63.0), -cos(flow.x + drift * 45.0));
	uv += vec2(0.0018, 0.0044) * curl * (1.0 + band);
	return vec3(uv.x, clamp(uv.y, 0.003, 0.997), length(local.xz));
}

// Longitude becomes singular at the pole. Widen the footprint as the
// meridians crowd together and let all bearings meet at a single density.
float cloud_sample(vec3 site, float lod) {
	float mip = max(lod, log2(0.54 / max(0.018, site.z)));
	vec2 uv = site.xy;
	float cap = exp2(min(8.0, mip)) / 1024.0;
	uv.y = clamp(uv.y, cap, 1.0 - cap);
	float density = textureLod(cloud_density, uv, mip).r;
	return mix(0.33, density, smoothstep(0.015, 0.174, site.z));
}

// Project the two moving banks onto the planet along the same solar ray.
float cloud_shadow(vec3 hit, float mu, float mip) {
	if (mu <= 0.0) {
		return 1.0;
	}
	float middle = 0.5 * (CLOUD_FLOOR + CLOUD_CEILING);
	float distance_low = sqrt(mu * mu + middle * middle - 1.0) - mu;
	float distance_high = sqrt(mu * mu + CIRRUS * CIRRUS - 1.0) - mu;
	vec3 low = weather_uv(hit + key_light * distance_low, 0.0);
	vec3 high = weather_uv(hit + key_light * distance_high, 1.0);
	float fog = cloud_sample(low, mip + 0.56);
	float ice = cloud_sample(high, mip + 0.8);
	float depth = 1.86 * fog * fog + 0.33 * ice * ice;
	return mix(1.0, exp(-depth / (0.62 + 0.48 * mu)), smoothstep(0.0, 0.18, mu));
}

// Integrate extinction front to back through a curved layer. Even a ray
// that misses the sea can pass through the upper part of a cloud bank.
vec4 weather(vec3 ray, float impact, float mip) {
	if (impact >= CIRRUS * CIRRUS) {
		return vec4(0.0);
	}
	vec3 high = shell_hit(ray, impact, CIRRUS);
	vec3 high_uv = weather_uv(high, 1.0);
	float ice = cloud_sample(high_uv, mip + 0.32);
	float wisps = smoothstep(0.35, 0.94, ice);
	wisps *= (1.0 - smoothstep(1.028, CIRRUS * CIRRUS, impact));
	vec3 blue = mix(cold, beam, 0.49);
	float day = smoothstep(-0.23, 0.50, dot(high, key_light));
	vec3 light = mix(blue, vec3(1.0), 0.57) * wisps * (0.028 + 0.21 * day);
	float transmittance = 1.0 - 0.20 * wisps;
	if (impact < CLOUD_CEILING * CLOUD_CEILING) {
		float top = sqrt(CLOUD_CEILING * CLOUD_CEILING - impact);
		float bottom = sqrt(max(0.0, CLOUD_FLOOR * CLOUD_FLOOR - impact));
		// Only long chords in a close pass need extra samples. Fade in one
		// fractional step at the base so the changing step count is continuous.
		float detail = smoothstep(361.0, 1281.0, radius_px);
		float count = CLOUD_STEPS + 19.0 * detail * smoothstep(0.012, 0.051, top - bottom);
		int steps = int(ceil(count));
		float step_length = (top - bottom) / count;
		vec3 step_ray = ray * step_length;
		mip = max(mip, log2(224.0 * step_length));
		vec3 pos = shell_hit(ray, impact, CLOUD_CEILING) + 0.5 * step_ray;
		for (int i = 0; i < steps; i++) {
			float weight = min(1.0, count - float(i));
			pos -= 0.5 * (1.0 - weight) * step_ray;
			float h = (length(pos) - CLOUD_FLOOR) / (CLOUD_CEILING - CLOUD_FLOOR);
			vec3 uv = weather_uv(pos, 0.0);
			// At grazing incidence a single pixel looks through a long chord.
			float cosine = max(0.001, -dot(pos, ray));
			float footprint = log2(268.0 / (radius_px * max(0.036, cosine)));
			float span = log2(207.0 * step_length / max(0.27, uv.z));
			float local_mip = max(mip, min(4.0, max(footprint, span)));
			float water = cloud_sample(uv, local_mip);
			float grain_mip = max(local_mip + 1.14, span + 2.14);
			float grain = textureLod(cloud_density, uv.xy * vec2(5.0, 4.0) + h * vec2(0.002, 0.004), grain_mip).r;
			grain = mix(0.32, grain, smoothstep(0.08, 0.35, uv.z));
			water += (grain - 0.32) * water * (1.0 - water) * 1.19;
			float height = 0.16 + 0.79 * water;
			float profile = smoothstep(0.0, 0.17, h) * smoothstep(-0.13, 0.18, height - h);
			float opacity = 1.0 - exp(-270.0 * step_length * weight * profile * smoothstep(0.03, 0.92, water));
			// Sample towards the sun. The bright silver edges occur where
			// the ray escapes the bank before crossing a taller column.
			float mu = dot(pos, key_light);
			vec3 ahead = pos + key_light * (0.014 - 0.008 * h);
			float shade = cloud_sample(weather_uv(ahead, 0.0), local_mip + 0.39);
			float blocker = shade * smoothstep(-0.29, 0.42, shade - h - 0.45 * mu);
			float sun = smoothstep(-0.12, 0.52, mu + 0.12 * h);
			float rim = max(0.0, water - shade);
			float golden = bell((mu + 0.018) * 6.2);
			vec3 tint = mix(vec3(0.84, 0.945, 1.0), vec3(1.0, 0.49, 0.19), 0.94 * golden);
			vec3 cloud = mix(blue, vec3(0.30, 0.50, 0.77), 0.53) * (0.081 + 0.28 * day + 0.088 * h);
			tint = mix(tint, vec3(1.0, 0.466, 0.126), 0.46 * (1.0 - metering.y) * sun);
			cloud += tint * (0.17 * golden + 0.91 * sun) * (0.68 + 0.52 * h + 0.93 * rim) * exp(-1.67 * blocker);
			light += cloud * (opacity * transmittance);
			transmittance *= 1.0 - opacity;
			pos += step_ray;
		}
	}
	return vec4(light, 1.0 - transmittance);
}
