// All winds advect a unit sphere in local coordinates. No longitude seam can
// enter a tracking shot, and the same surface continues moving in the wide view.
vec3 wind_at(vec3 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * p.x - s * p.z, p.y, c * p.z + s * p.x);
}

vec3 mercury_basins(float value, vec3 stone) {
	float basalt = smoothstep(0.21, 0.63, value);
	vec3 regolith = mix(vec3(0.19, 0.21, 0.26), vec3(0.83, 0.75, 0.66), basalt);
	vec3 ejecta = vec3(0.95, 0.95, 0.91) * smoothstep(0.50, 0.87, value);
	return regolith * (0.75 + 0.34 * stone) + ejecta * 0.54;
}

vec3 mars_surface(vec3 p, vec3 terrain) {
	float cap = smoothstep(0.35, 0.77, terrain.b);
	vec3 ground = terrain * vec3(1.12, 1.01, 0.89) + vec3(0.038, 0.021, 0.012);
	// The high-altitude dust follows the mid-latitude winds over the fixed map.
	vec3 air = wind_at(p, elapsed * 0.033 + 0.48 * sin(4.3 * p.y));
	float gust = surface(convection, air * vec3(0.63, 1.4, 0.63), air * air);
	float wisps = surface(convection, air * vec3(1.6, 4.6, 1.6) + 0.36 * gust, air * air);
	float sand = smoothstep(0.49, 0.76, 0.64 * gust + 0.45 * wisps);
	ground = mix(ground, vec3(1.0, 0.62, 0.31), 0.29 * sand * (1.0 - cap));
	return mix(ground, vec3(0.91, 0.91, 0.90), cap);
}

vec3 venus_clouds(vec3 p) {
	// A swift equatorial current folds the broad chevron around slower polar vortices.
	float latitude = p.y;
	float pole = smoothstep(0.66, 1.0, abs(latitude));
	float shear = 1.62 * sqrt(latitude * latitude + 0.028) - 3.9 * pole;
	vec3 air = wind_at(p, -0.064 * elapsed + shear);
	float fold = surface(convection, air * vec3(0.65, 1.23, 0.65), air * air);
	vec3 layer = wind_at(air, 0.35 * (fold - 0.5) + 0.16 * sin(0.08 * elapsed + latitude * 6.0));
	float waves = surface(convection, layer * vec3(1.41, 3.5, 1.41) + 0.35 * fold, layer * layer);
	float fine = surface(noise, layer * vec3(3.8, 9.0, 3.8) + 0.30 * waves, layer * layer);
	float streak = 0.5 + 0.5 * sin(18.0 * latitude + 5.1 * fold + 1.9 * waves + air.x * 2.6);
	float density = 0.51 * fold + 0.29 * waves + 0.21 * fine + 0.14 * streak;
	// Two darker cores turn together inside a tightly folded polar collar.
	vec2 swirl = wind_at(layer, -elapsed * 0.21 + 5.3 * pole + 1.06 * waves).xz;
	float core = length(vec2(abs(swirl.x) - 0.14, swirl.y * 1.28)) + (fine - 0.5) * 0.074;
	float collar = 1.0 - smoothstep(0.0, 0.15, abs(core - 0.17));
	density += pole * (0.055 + 0.10 * collar - 0.30 * (1.0 - smoothstep(0.03, 0.16, core)));
	vec3 gold = mix(vec3(0.51, 0.215, 0.052), vec3(0.97, 0.655, 0.28), smoothstep(0.25, 0.54, density));
	return mix(gold, vec3(1.0, 0.93, 0.73), smoothstep(0.46, 0.83, density));
}

vec3 uranus_haze(vec3 p, float veil) {
	float latitude = p.y + 0.009 * (veil - 0.5);
	float band = sin(48.0 * latitude + 1.35 * sin(23.0 * latitude));
	float cap = smoothstep(0.54, 0.71, abs(latitude));
	float edge = 1.0 - smoothstep(0.0, 0.045, abs(abs(latitude) - 0.62));
	float mist = 0.29 + 0.33 * cap + 0.12 * edge + 0.06 * band + 0.21 * veil;
	return mix(vec3(0.11, 0.58, 0.72), vec3(0.82, 1.0, 0.98), mist);
}

float uranus_ring_shadow(vec3 p, vec3 light) {
	float travel = -p.y * sign(light.y) / max(0.001, abs(light.y));
	float r = length(p.xz + light.xz * travel) / 2.4;
	float blur = 0.007 + 0.012 * max(0.0, travel);
	float shade = 1.0 - smoothstep(0.0, blur, abs(r - 0.841));
	shade += 0.54 * (1.0 - smoothstep(0.0, blur, abs(r - 0.771)));
	shade += 0.41 * (1.0 - smoothstep(0.0, blur, abs(r - 0.674)));
	return 1.0 - step(0.0, travel) * 0.24 * shade;
}

vec3 neptune_weather(vec3 p, float bands) {
	// The dark vortex and its bright companion clouds are carried by the
	// rotating planet. Stretch the fast cirrus in the zonal wind above them.
	vec3 delta = p - normalize(vec3(-0.20, -0.28, 0.94));
	float along = dot(delta, vec3(0.978, 0.0, 0.208));
	float across = delta.y - 0.065 * along + 0.20 * along * along;
	float dist = length(vec3(delta.x * 3.58, across * 7.75, delta.z * 3.58));
	float bend = 1.0 - smoothstep(0.65, 1.85, dist);
	vec3 air = p;
	air.y -= (across * 0.76 + along * 0.14) * bend;
	vec3 jet = wind_at(air, 0.080 * elapsed + 0.52 * sin(8.0 * air.y));
	float veil = surface(convection, jet * vec3(1.1, 4.8, 1.1), jet * jet);
	float ice = surface(convection, jet * vec3(1.6, 12.0, 1.6) + veil * 0.23, jet * jet);
	float eye = dist + 0.32 * (veil - 0.5) + 0.14 * (ice - 0.5);
	float vortex = 1.0 - smoothstep(0.39, 1.25, eye);
	// Companion cirrus gathers on the upstream shoulder and trails away in the jet.
	float wake = exp(-abs(across - 0.135 + along * along * 0.58 + (veil - 0.5) * 0.084) * 31.0);
	wake *= smoothstep(-0.41, -0.09, along) * (1.0 - smoothstep(0.12, 0.47, along)) * step(-0.4, delta.z);
	float zone = smoothstep(0.32, 0.65, bands + 0.11 * (veil - 0.5));
	vec3 ocean_blue = mix(vec3(0.036, 0.105, 0.44), vec3(0.16, 0.55, 1.0), zone);
	ocean_blue = mix(ocean_blue, vec3(0.028, 0.065, 0.24) + vec3(0.05, 0.12, 0.18) * veil, 0.90 * vortex);
	float cloud = smoothstep(0.62, 0.81, ice * 0.61 + veil * 0.39 + wake * 0.27) * (1.0 - 0.84 * vortex);
	float edge = smoothstep(0.14, 0.4, p.y) * (1.0 - smoothstep(0.40, 0.68, p.y));
	cloud += 0.7 * edge * smoothstep(0.58, 0.74, ice);
	return mix(ocean_blue, vec3(0.75, 0.93, 1.0), clamp(cloud, 0.0, 0.98));
}
