// A window into the rain. The wall, open court, cast plantain shadow and
// desktop are four separate planes. Distances in the aperture use paper units.
uniform vec3 window_uv;

float aperture(vec2 p) {
	return length((p - window_uv.xy) * vec2(extent.x / extent.y, 1.0)) / max(0.001, window_uv.z);
}

float candle_sway() {
	return 0.66 * sin(wind * 5.67) + 0.29 * sin(wind * 13.13) - 1.9 * breeze(vec2(0.83, 0.5));
}

vec4 moon_window(vec4 meadow, vec2 p, vec2 leaf, vec2 desk, vec3 age, float fibre) {
	float dist = aperture(p);
	float light = smoothstep(0.34, 1.32, spread);
	vec2 wick = (desk - vec2(0.735, 0.134)) * vec2(1.5, 1.0);
	float sway = candle_sway();
	float glow = max(0.0, 1.0 - length(wick) * 1.58 + 0.023 * sway);
	vec2 silhouette = leaf - vec2(0.207 + 0.036 * sway, -0.041);
	float shade = load_ink(bough, clamp(silhouette, vec2(0.0), vec2(1.0)), 3.61);
	shade *= smoothstep(-0.001, 0.142, silhouette.x) * (1.0 - smoothstep(0.81, 1.06, silhouette.x)) * smoothstep(0.0, 0.15, silhouette.y);
	vec3 warm = night ? vec3(0.216, 0.148, 0.117) : vec3(0.951, 0.836, 0.661);
	vec4 wall = glaze(vec4(0.0), warm, light * (0.16 + 0.39 * glow));
	wall = glaze(wall, night ? vec3(0.042, 0.035, 0.042) : vec3(0.42, 0.35, 0.28), light * shade * 0.23);
	vec3 wood = night ? vec3(0.056, 0.034, 0.031) : vec3(0.187, 0.116, 0.077);
	float brush = noise(vec2(155.0 * dist, p.y * 96.0)) + 0.35 * fibre;
	float ring = dist + (fibre - 0.5) * 0.0039 + 0.0021 * sin(p.x * 214.0 + p.y * 166.0);
	float join = smoothstep(0.989, 0.996, ring) * (1.0 - smoothstep(1.041, 1.053, ring));
	join += smoothstep(1.067, 1.071, ring) * (1.0 - smoothstep(1.075, 1.081, ring));
	vec4 inside = glaze(meadow, night ? vec3(0.334, 0.452, 0.481) : vec3(0.67, 0.78, 0.745), 0.12 * light);
	inside = paint_plate(inside, bough, leaf, bough_rect.zw, 0.935, age.z, wet.z);
	vec4 plaster = mix(inside, wall, smoothstep(0.998, 1.006, dist));
	plaster = glaze(plaster, wood, light * join * (0.51 + 0.54 * brush));
	float lip = 1.0 - smoothstep(0.001, 0.012, abs(ring - 1.034));
	plaster = glaze(plaster, vec3(0.85, 0.572, 0.268), lip * (0.08 + 0.29 * glow) * light);
	// Wooden fretwork at the sides. Narrow strips of broken brush retain
	// the original fibre in the frame and preserve space for the inscription.
	float x = min(p.x, 1.0 - p.x) * max(0.523, extent.x / extent.y);
	if (x < 0.075) {
		float rib = abs(x - 0.021);
		float joint = abs(fract(8.3 * p.y + 0.29) - 0.5);
		float fret = 1.0 - smoothstep(0.002, 0.004, abs(max(abs(x - 0.021), joint * 0.121) - 0.031));
		float post = max(1.0 - smoothstep(0.006, 0.012, rib), fret);
		plaster = glaze(plaster, wood, light * post * (0.34 + 0.61 * brush) * (1.0 - smoothstep(0.39, 0.493, desk.y) * smoothstep(0.13, 0.37, desk.x)));
	}
	plaster = paint_plate(plaster, shore, desk, shore_rect.zw, 1.0, age.y, wet.y);
	float burning = smoothstep(0.09, 0.62, age.y);
	plaster = glaze(plaster, vec3(1.0, 0.543, 0.179), glow * glow * burning * (night ? 0.43 : 0.112));
	if (abs(wick.x) < 0.13 && abs(wick.y) < 0.22) {
		float t = -wick.y / (0.115 + 0.011 * sway + 0.007 * sin(17.3 * wind));
		float offset = wick.x + 0.008 * t * sway - 0.004 * sin(t * 4.3 + wind * 5.37);
		float flame = length(vec2(offset / (0.025 * max(0.29, 1.0 - t)), (t - 0.39) * 1.87));
		float wick_light = 1.0 - smoothstep(0.44, 1.19, flame);
		float hot = 1.0 - smoothstep(0.11, 0.91, flame);
		plaster = glaze(plaster, vec3(1.0, 0.354, 0.026), wick_light * burning);
		plaster = glaze(plaster, vec3(1.0, 0.969, 0.694), hot * burning);
	}
	vec2 tea = desk - vec2(0.515, 0.638);
	if (abs(tea.x) < 0.18 && tea.y <= 0.008 && tea.y > -0.403) {
		float h = -tea.y / 0.4;
		float t = wind - h * 7.9;
		float plume = 0.034 * sin(t * 0.84) + 0.021 * sin(0.473 * t + 0.65) + 0.04 * sway * h * h;
		float spiral = 0.058 * h * sin(h * 10.7 + 0.744 * t);
		float mist = wash_noise(tea * vec2(43.0, 20.0) + vec2(6.72 * h, wind * 0.68));
		float vapour = exp(-pow(abs(tea.x - plume - spiral) / (0.012 + h * 0.038), 2.0));
		vapour += 0.59 * exp(-pow(abs(tea.x + 0.022 + plume * 0.39 + spiral) / (0.018 + h * 0.027), 2.0));
		vapour *= smoothstep(0.0, 0.093, h) * (1.0 - smoothstep(0.29, 1.0, h)) * mist;
		plaster = glaze(plaster, night ? vec3(0.97, 0.925, 0.821) : vec3(0.37, 0.388, 0.389), vapour * burning * (night ? 0.67 : 0.37));
	}
	return plaster;
}

float lattice_pane(vec2 q) {
	float wall = 1.0 - smoothstep(0.9, 1.02, max(abs(q.x), abs(q.y)));
	vec2 bars = abs(fract(q * vec2(2.6, 2.9)) - 0.5);
	return wall * (0.24 + 0.76 * smoothstep(0.048, 0.19, min(bars.x, bars.y)));
}

// A returning lantern answers the first light. The silhouette passes behind
// the paper before the second window lights up.
vec4 returning_light(vec4 ground, vec2 q, float age) {
	if (night) {
		vec2 sky = q * vec2(5.37, 17.1);
		float flakes = wash_noise(sky) * 0.093 + noise(q * vec2(183.7, 342.1)) * 0.028;
		float white = smoothstep(0.213, 0.57, q.y + flakes * 0.44) * (1.0 - smoothstep(0.021, 0.59, ground.a));
		float hollow = 1.0 - smoothstep(0.04, 0.58, abs(q.x - 0.28));
		float cover = smoothstep(0.55, 0.716, q.y + 0.17 * (q.x - 0.5) + flakes * 0.34);
		ground = glaze(ground, vec3(0.63, 0.748, 0.887), white * (0.17 + 0.29 * cover + 0.15 * hollow + flakes) * smoothstep(0.16, 1.3, age));
	}
	if (q.x < 0.435 || q.x > 1.0 || q.y < 0.29 || age < 0.02) {
		return ground;
	}
	float t = page_time;
	float dark = night ? 1.0 : 0.48;
	float light = smoothstep(0.1, 1.02, age) * dark;
	vec2 center = vec2(0.71, 0.59);
	float flame = smoothstep(17.7, 19.05, t);
	float door = max(abs(q.x - center.x) * 1.47, abs(q.y - center.y) * 0.55);
	float open = (1.0 - smoothstep(0.033, 0.04, door)) * smoothstep(12.0, 14.0, t);
	open *= 1.0 - smoothstep(24.2, 25.63, t);
	float splash = max(0.0, 1.0 - length((q - vec2(0.674, 0.694)) * vec2(7.0, 13.7)));
	float shine = 0.55 * open + 0.25 * splash * smoothstep(12.0, 14.0, t) * (1.0 - smoothstep(24.2, 25.63, t));
	for (int i=0; i<2; i++) {
		vec2 origin = i == 0 ? vec2(0.629, 0.569) : vec2(0.833, 0.55);
		vec2 w = (q - origin) * (i == 0 ? vec2(59.0, 47.0) : vec2(53.0, 44.0));
		float halo = 1.0 - smoothstep(0.25, 5.08, length(w));
		float walk = -1.73 + 3.58 * smoothstep(9.9, 13.19, t);
		float head = length((w - vec2(walk, -0.18)) * vec2(1.0, 0.89));
		float figure = min(head, length((w - vec2(walk, 0.9)) * vec2(0.62, 0.38)));
		float silhouette = i == 0 ? 1.0 - smoothstep(0.22, 0.42, figure) : 0.0;
		float level = i == 0 ? 0.976 : flame;
		shine += (0.85 * lattice_pane(w) * (1.0 - 0.81 * silhouette) + 0.39 * halo * halo) * level;
	}
	return glaze(ground, vec3(1.0, 0.65 + 0.034 * sin(wind * 2.2), 0.213), light * shine);
}

// The foothills are erased and re-established in successive veils. The
// brighter cuts only occur at the edges facing out of the cloud bank.
vec4 sea_of_clouds(vec4 paint, vec2 p, float cloud, float fibre) {
	if (season != ISLE && season != SHU && season != TEMPLE) {
		return paint;
	}
	vec2 q = vec2(p.x * extent.x / extent.y, p.y);
	float ridge = 0.623 + 0.086 * sin(5.7 * q.x + 0.193 * wind) - 0.235 * airflow.z;
	if (season == SHU) {
		ridge += 0.27 * p.x - 0.078;
	} else if (season == TEMPLE) {
		ridge += 0.31 + 0.139 * p.x;
	}
	if (p.y < ridge - 0.39 && vision != DRAGON) {
		return paint;
	}
	float billow = wash_noise(q * vec2(3.1, 7.21) + vec2(0.137 * wind, -0.036 * wind));
	float rift = wash_noise(q * vec2(5.33, 13.72) - vec2(0.071 * wind, 0.013 * wind));
	float rim = p.y - ridge + 0.239 * (billow - 0.52) + 0.171 * (rift - 0.49);
	float curl = 1.0 - smoothstep(0.002, 0.152, abs(rim + 0.043));
	float veil = smoothstep(-0.183, 0.178, rim);
	float rise = season == ISLE ? 0.92 : (0.29 + 0.695 * airflow.z);
	float wisp = 0.58 * cloud + 0.19 * billow + 0.23 * rift;
	float weight = veil * rise * (0.59 + 0.46 * wisp) + 0.27 * curl * smoothstep(0.25, 0.83, wisp);
	if (vision == DRAGON) {
		float reveal = smoothstep(11.4, 16.0, page_time) * (1.0 - smoothstep(20.0, 24.3, page_time));
		vec2 valley = (p - shore_rect.xy) / shore_rect.zw;
		float mask = length((valley - vec2(0.485, 0.469)) * vec2(6.71, 3.83));
		float head = 1.0 - smoothstep(0.693, 1.62, mask + 0.684 * (wisp - 0.5));
		float smoke = 0.106 + 0.31 * veil + 0.21 * curl + head * (0.32 + 0.43 * wisp);
		weight = mix(smoke, 0.14 * veil + 0.17 * curl, reveal);
	}
	float luminance = clamp(0.9 * wisp + 0.42 * rift + 0.1 * fibre + 0.07 * curl, 0.0, 1.0);
	vec3 fog = night ? mix(vec3(0.079, 0.12, 0.165), vec3(0.58, 0.69, 0.73), luminance) : mix(vec3(0.729, 0.787, 0.79), vec3(1.0, 1.0, 0.992), luminance);
	float bottom = season == ISLE ? 1.0 - 0.58 * smoothstep(0.81, 1.06, p.y) : 1.0;
	return glaze(paint, fog, weight * bottom * smoothstep(0.33, 2.34, spread));
}


// The lower stream doubles back twice. Follow its banks in painted
// coordinates. The ink of rocks, robes and sleeves cuts away the wash.
uniform vec2 stream[14];

vec4 winding_stream(vec4 paint, vec2 q, float age, float fibre) {
	if (q.x < 0.09 || q.y < 0.418 || q.x > 0.867 || q.y > 1.0) {
		return paint;
	}
	int k = 1;
	for (int i=1; i<13; i++) {
		if (q.y > stream[i].y) { k = i + 1; }
	}
	vec2 from = stream[k - 1];
	vec2 to = stream[k];
	float u = clamp((q.y - from.y) / (to.y - from.y), 0.0, 1.0);
	float x = q.x - mix(from.x, to.x, u);
	float half_width = 0.031 + 0.277 * (q.y - 0.416);
	if (k == 8 || k == 9) {
		half_width += 0.249 * smoothstep(0.637, 0.712, q.y) * (1.0 - smoothstep(0.704, 0.773, q.y));
	}
	float alpha = 1.0 - smoothstep(half_width * 0.77, half_width * 1.17, abs(x));
	alpha *= smoothstep(0.958, 0.999, darkest(textureLod(shore, q, 0.19).rgb));
	alpha *= smoothstep(0.036, 0.69, age) * smoothstep(0.419, 0.469, q.y);
	if (alpha < 0.003) { return paint; }
	float edge = load_ink(shore, q, 5.37);
	vec2 water = vec2(37.0 * q.x, 411.0 * q.y - current * 2.61);
	water.x += 1.21 * sin(14.8 * q.y + current * 0.46);
	float wrinkled = noise(water + 1.48 * noise(water * 0.27));
	float spark = smoothstep(0.71, 0.96, wrinkled - 0.16 * fibre);
	float dye = wash_noise(vec2(q.x * 17.13 + wind * 0.16, q.y * 29.07 - 0.073 * current));
	float shade = 0.098 + 0.17 * dye + 0.14 * wrinkled + 0.58 * edge;
	vec3 river = night ? vec3(0.31, 0.583, 0.618) : vec3(0.433, 0.711, 0.691);
	paint = glaze(paint, river, alpha * shade * (night ? 0.81 : 0.68));
	return glaze(paint, vec3(1.0, 0.955, 0.813), alpha * spark * (night ? 0.38 : 0.84));
}
