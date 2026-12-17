// Use the same projected site for the scan front and the final particle.
// Start all three spirals inside the growing sphere, just below its center.
vec3 launch(vec3 site, float lane, float seed, float variety, float time) {
	float rise = 1.0 - pow(1.0 - time, 1.87);
	float theta = lane * (TAU / 3.0) + 7.2 * time + 0.48 * seed;
	float spread = sin(PI * time);
	float bank = 0.95 + 0.35 * seed + 0.14 * sin(variety * TAU);
	vec3 source = vec3(0.0, -0.42 * radius_px / whole_radius, 0.0);
	vec3 target = vec3(site.xy * radius_px / whole_radius, site.z);
	vec3 helix = vec3(cos(theta), 0.07 + 0.14 * variety, sin(theta));
	vec3 path = source * (1.0 - rise) + helix * bank * spread;
	path.y += (0.10 + 0.64 * seed) * rise;
	float lock_in = smoothstep(0.24 + 0.27 * seed, 0.94, time);
	return mix(path, target * (1.0 + 0.47 * spread), lock_in);
}

// Unwind in depth around the pole of the status seal. A few high-speed
// particles clear the ring while its core settles around the result icon.
vec3 release_point(vec3 site, float seed, float variety, float time) {
	float t = smoothstep(0.12 + 0.13 * variety, 0.77 + 0.10 * seed, time);
	float phase = atan(site.y, site.x) - 1.61 * t - 1.39 * site.z * sin(t * PI);
	float orbit = 0.544 + 0.22 * seed * seed * seed;
	float radius = mix(length(site.xy), orbit, t);
	float z = mix(site.z, 0.057 * cos(phase * 3.0 + 6.28 * time), t);
	float wave = sin(phase * 3.0 + 7.51 * time + seed * 2.43 + 1.89 * site.z);
	wave += 0.28 * sin(phase * 7.0 - 13.41 * time);
	radius += (0.31 + 0.34 * variety + 0.17 * wave) * sin(t * PI);
	z += sin(t * PI) * (0.32 * wave + seed - 0.51);
	if (variety > 0.74) {
		float flight = smoothstep(0.36 + 0.12 * seed, 1.2, time);
		radius += flight * (0.43 + 1.44 * seed);
		z += flight * (1.68 * variety - 1.24);
	} else {
		phase -= 0.48 * time;
		radius += 0.038 * wave * t;
	}
	return vec3(vec2(cos(phase), sin(phase)) * radius, z);
}

// Fibonacci sampling gives equal area per site on the sphere. Evaluate the
// trajectory at both ends of a virtual shutter for continuous motion blur.
vec2 orbit_point(int id, vec2 uv, out vec3 tint, out float alpha) {
	float i = float(id);
	float y = 1.0 - (i + 0.5) / float(rows * columns);
	float z = sqrt(max(0.001, 1.0 - y * y));
	float longitude = fract(i * 0.618033989) - 0.5;
	float azimuth = longitude * TAU;
	vec3 site = vec3(z * sin(azimuth), y, z * cos(azimuth));
	vec3 geo = textureLod(coast, vec2(longitude + 0.5, 0.5 - asin(y) / PI), 0.0).rgb;
	vec3 world = orientation * site;
	float seed = hash21(vec2(i, 4.6));
	float variety = hash21(vec2(15.52, i));
	float strength;
	vec3 point;
	vec3 last;
	if (finale >= 0.1) {
		point = release_point(world, seed, variety, finale);
		last = release_point(world, seed, variety, finale - shutter.y);
		strength = smoothstep(0.10, 0.43, finale) * (0.37 + 0.73 * seed);
		strength *= 1.0 - 0.39 * smoothstep(0.58, 0.91, finale);
		tint = mix(mix(cold, beam, variety), outcome_color, smoothstep(0.28, 0.87, finale) * (0.39 + 0.61 * seed));
	} else {
		float start = 0.012 + 0.147 * seed;
		float arrival = (1.72 - project_point(world).y) / 3.44;
		float duration = (arrival - start) * (0.33 + 0.67 * variety);
		float life = clamp((reveal - start) / duration, 0.0, 1.0);
		float prev = clamp((reveal - shutter.x - start) / duration, 0.0, 1.0);
		float lane = float(id % 3);
		point = launch(world, lane, seed, variety, life);
		last = launch(world, lane, seed, variety, prev);
		float anchor = smoothstep(0.55, 0.94, life);
		strength = smoothstep(0.04, 0.34, life) * (1.0 - smoothstep(arrival, arrival + 0.04, reveal));
		strength *= mix(0.46, 0.94, anchor) * (0.45 + 0.55 * smoothstep(-0.55, 0.64, point.z));
		tint = mix(cold, beam, 0.24 + 0.76 * variety);
		if (id % 3 == 1 && seed > 0.51) {
			tint = mix(signal_color, tint, anchor);
		}
	}
	tint = mix(tint, signal_color, smoothstep(0.45, 0.85, geo.b) * 0.79);
	float scale = clamp(whole_radius / 192.0, 0.46, 2.32);
	float width = scale * (0.54 + 0.72 * variety + 0.30 * geo.r) * eye / (eye - point.z);
	vec2 p = project_point(point);
	float distance_fade = 1.0 - smoothstep(1.65, 2.48, length(p));
	vec2 motion = (p - project_point(last)) * whole_radius;
	float stretch;
	vec2 quad = swept_quad(uv, motion, width * 7.0, 18.0 * scale, stretch);
	float dim = inversesqrt(1.0 + 0.12 * stretch / width);
	alpha = strength * (0.26 + 0.57 * geo.r + 0.43 * geo.b + 0.19 * seed) * distance_fade * dim;
	// During the scan the emerging surface hides the incoming particles.
	float body = radius_px / whole_radius;
	float surface = smoothstep(-0.06, 0.04, p.y / body - (1.72 - 3.44 * reveal));
	alpha *= 1.0 - surface * (1.0 - smoothstep(body - 0.018, body + 0.02, length(p)));
	return p * whole_radius + quad;
}
