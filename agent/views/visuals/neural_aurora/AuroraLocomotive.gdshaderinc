// All dimensions are in locomotive heights. Translational distance along
// the rails drives the axles, the connecting rods and the exhaust cadence.
vec3 brass() {
	return vec3(1.0, 0.514, 0.139);
}

vec3 iron(vec2 p) {
	float polish = noise(p * 63.0);
	return mix(nightside.rgb, air.rgb, 0.19 * polish + 0.18) * (0.037 + 0.043 * polish);
}

vec4 wheel(vec2 p, float radius, float travel, float aa) {
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001) + travel / radius;
	float mask = cover(r - radius, aa);
	float tread = filament(r - 0.899 * radius, 0.007, aa);
	float rim = filament(r - radius, 0.0046, aa);
	float spokes = filament(sin(angle * 6.0) * r, 0.0071, aa);
	float hub = filament(r - 0.23 * radius, 0.009, aa);
	float light = 0.58 + 0.34 * p.y / radius;
	vec3 carmine = vec3(0.71, 0.052, 0.021);
	vec3 paint = nightside.rgb * 0.047 + carmine * (0.47 * spokes + 0.21 * tread);
	paint += brass() * (0.26 * tread + 0.48 * hub + 0.19 * rim);
	return vec4(paint * mask * light + air.rgb * rim * 0.24, mask);
}

vec4 locomotive(vec2 p, float travel, float aa) {
	float x = p.x;
	float y = p.y;
	float beam = box_distance(p - vec2(1.149, 0.291), vec2(1.08, 0.054));
	float cab = box_distance(p - vec2(0.423, 0.582), vec2(0.297, 0.283));
	float roof = box_distance(p - vec2(0.419, 0.885), vec2(0.397, 0.036));
	float cylinder = box_distance(p - vec2(1.332, 0.516), vec2(0.746, 0.122)) - 0.054;
	float nose = box_distance(p - vec2(2.113, 0.52), vec2(0.051, 0.184));
	float jacket = min(cylinder, nose);
	float dome = length(vec2(x - 0.997, max(0.0, y - 0.714))) - 0.088;
	dome = max(dome, 0.643 - y);
	float funnel = max(abs(x - 1.849) - 0.041 - 0.148 * max(0.0, y - 0.66), abs(y - 0.789) - 0.151);
	float lid = box_distance(p - vec2(1.849, 0.943), vec2(0.126, 0.024));
	float stack = min(funnel, lid);
	float frame = min(min(cab, roof), min(beam, jacket));
	float panel = min(frame, min(dome, stack));
	float mask = cover(panel, aa);
	vec3 metal = iron(p);
	vec3 gold = brass();
	float reflection = 0.013 + 0.089 * square(0.5 + 0.5 * cos(31.1 * y - 0.963));
	vec3 coat = mix(nightside.rgb, air.rgb, 0.58) * reflection;
	if (variant_id % 2 == 0) {
		coat = mix(vec3(0.71, 0.026, 0.016), daystar.rgb, 0.073) * reflection * 1.68;
	}
	float rings = abs(repeat_center(x - 0.831, 3.93));
	vec3 boiler = coat + gold * (0.29 * filament(rings - 0.039, 0.013, aa * 3.93));
	boiler += mix(daystar.rgb, air.rgb, 0.42) * filament(y - 0.633, 0.012, aa) * 0.18;
	vec3 color = mix(metal, boiler, cover(jacket, aa));
	color += gold * (0.16 * filament(jacket, 0.008, aa) + 0.27 * filament(panel, 0.009, aa));
	float stripe = filament(y - 0.348, 0.011, aa) + filament(y - 0.291, 0.008, aa);
	color += vec3(1.0, 0.096, 0.023) * 0.55 * stripe;
	color += gold * 0.31 * (filament(lid, 0.007, aa) + filament(dome, 0.006, aa));
	vec2 q = vec2(abs(x - 0.421) - 0.122, y - 0.684);
	float window = box_distance(q, vec2(0.079, 0.081)) - 0.021;
	float panes = stroke(q.x, 0.006, aa) + stroke(q.y, 0.006, aa);
	color += gold * (0.73 - 0.31 * panes) * cover(window, aa);
	color += gold * (0.24 * filament(window - 0.016, 0.006, aa) + 0.26 * filament(roof, 0.006, aa));
	float emblem = length(vec2(x - 0.421, y - 0.449));
	color += gold * (0.37 * filament(emblem - 0.069, 0.012, aa) + 0.36 * filament(emblem - 0.041, 0.006, aa));
	float rivet_line = max(abs(repeat_center(p.x, 13.6)) - 0.118, abs(y - 0.287) * 11.1 - 0.097);
	color += gold * cover(rivet_line, aa * 11.1) * 0.54;
	float pipe = segment(p, vec2(0.723, 0.563), vec2(1.996, 0.563));
	pipe = min(pipe, segment(p, vec2(1.996, 0.563), vec2(2.057, 0.441)));
	color += gold * (0.27 * filament(pipe, 0.006, aa) + 0.069 * filament(pipe - 0.011, 0.004, aa));
	float seals = stroke(rings - 0.091, 0.021, aa * 3.93) * cover(jacket, aa);
	color += gold * 0.091 * seals;
	color += gold * 0.22 * filament(cab + 0.017, 0.008, aa);
	color += air.rgb * 0.057 * filament(y - 0.46, 0.025, aa);
	color *= mask;
	// Three large coupled wheels and two smaller leading wheels.
	vec2 drive = vec2(repeat_center(x - 0.355, 1.0 / 0.434) * 0.434, y - 0.202);
	vec4 tire = wheel(drive, 0.196, travel, aa) * smoothstep(0.132, 0.15, x);
	if (x > 1.431) {
		tire = wheel(vec2(abs(x - 1.814) - 0.157, y - 0.127), 0.121, travel, aa);
	}
	color = color * (1.0 - tire.a) + tire.rgb;
	mask = max(mask, tire.a);
	vec2 pin = 0.104 * axis(-travel / 0.196);
	float rod = segment(p - pin, vec2(0.355, 0.202), vec2(1.223, 0.202));
	float crank = segment(p, vec2(1.223, 0.202) + pin, vec2(1.781 + pin.x, 0.224));
	float piston = min(rod - 0.021, crank - 0.022);
	float linkage = cover(piston, aa);
	color = mix(color, mix(gold, vec3(0.81, 0.97, 1.0), 0.53) * (0.18 + 0.43 * filament(piston, 0.006, aa)), linkage);
	mask = max(mask, linkage);
	float rivet = length(drive - pin);
	color += gold * cover(rivet - 0.033, aa) * 0.84 * cover(x - 1.42, aa) * smoothstep(0.132, 0.15, x);
	float front = box_distance(p - vec2(1.86, 0.223), vec2(0.129, 0.053)) - 0.014;
	float boss = cover(front, aa);
	color = mix(color, metal + gold * 0.31 * filament(front, 0.009, aa), boss);
	mask = max(mask, boss);
	float guard = box_distance(vec2(x - 2.223 + 0.74 * (y - 0.156), y - 0.156), vec2(0.079, 0.103));
	color += vec3(0.54, 0.037, 0.011) * cover(guard, aa) + gold * 0.31 * filament(guard, 0.006, aa);
	mask = max(mask, cover(guard, aa));
	// Headlight and red firebox below the cab.
	color += vec3(1.0, 0.096, 0.001) * 0.47 * glow_line(length((p - vec2(0.397, 0.263)) * vec2(0.51, 1.47)), 0.067);
	color += streetlight(p - vec2(2.143, 0.563), aa) * 2.21;
	return vec4(color, mask);
}

vec4 carriage(vec2 p, float seed, float travel, float aa) {
	vec2 center = p - vec2(1.138, 0.471);
	float body = box_distance(center, vec2(1.024, 0.223)) - 0.033;
	float roof = box_distance(center - vec2(0.0, 0.267), vec2(1.067, 0.039)) - 0.027;
	float coupler = box_distance(center + vec2(0.0, 0.312), vec2(1.141, 0.021));
	float wall = min(body, min(roof, coupler));
	float mask = cover(wall, aa);
	vec3 metal = mix(iron(p), jewel.rgb * 0.113, 0.58);
	vec3 gold = brass();
	vec2 pane = vec2(repeat_center(center.x, 4.91) * 0.204, center.y - 0.057);
	float d = box_distance(pane, vec2(0.048, 0.077)) - 0.014;
	float cabin = cover(d, aa) * cover(abs(center.x) - 0.938, aa);
	float k = hash21(vec2(floor(4.91 * center.x + 0.5), seed));
	float shade = smoothstep(0.0, 0.041, pane.x + (k - 0.297) * 0.197);
	vec3 windows = mix(gold, vec3(1.0, 0.18, 0.012), 0.36 * k) * (0.29 + 0.73 * shade);
	if (echo_kind == CABIN) {
		vec2 stage = vec2(0.59 * center.x + 0.257 * (seed - 0.5), -3.31 * pane.y);
		vec3 picture = recall(stage) * 1.01;
		windows = mix(windows, picture + windows * 0.147, echo_weight);
	}
	windows *= 0.83 + 0.12 * cos(37.17 * k + travel);
	float runner = filament(abs(center.y - 0.021) - 0.189, 0.007, aa);
	float edge = 0.21 * filament(body, 0.009, aa) + 0.23 * filament(roof, 0.012, aa);
	vec3 rgb = mix(metal, windows, cabin) + gold * (runner * 0.29 + edge);
	float divider = stroke(pane.x, 0.0054, aa);
	float bars = stroke(pane.y - 0.036, 0.004, aa);
	rgb *= 1.0 - (0.31 * divider + 0.43 * bars) * cabin;
	float louvers = stroke(abs(pane.x) - 0.093, 0.0036, aa) * cover(abs(center.y - 0.042) - 0.214, aa);
	rgb += gold * (0.063 * louvers + 0.095 * filament(d - 0.011, 0.006, aa));
	float gleam = exp(-abs(center.y - 0.063) * 14.3) * 0.124;
	rgb += gold * gleam * (0.57 + 0.37 * sin(17.0 * seed + travel + p.x * 7.3));
	rgb *= mask;
	vec2 hub = vec2(abs(abs(center.x) - 0.748) - 0.164, p.y - 0.126);
	vec4 tire = wheel(hub, 0.12, travel, aa);
	rgb = rgb * (1.0 - tire.a) + tire.rgb;
	return vec4(rgb, max(mask, tire.a));
}

vec4 steam_cloud(vec2 p, float life, float seed) {
	float t = voyage.x;
	float clouds = turbulence(p * 2.67 + seed * 21.0 - t * 0.057);
	float curls = turbulence(p * 5.41 + 3.21 * clouds - life * 2.84);
	float spray = turbulence(p * 14.2 - 2.7 * curls);
	float dist = length(p) + 0.44 * (clouds - 0.53) + 0.24 * (curls - 0.5) + 0.081 * spray;
	float mist = (1.0 - smoothstep(0.24, 0.891, dist)) * smoothstep(0.0, 0.043, life) * (1.0 - smoothstep(0.23, 1.0, life));
	float backlight = smoothstep(0.097, 0.72, p.y + 0.62 * curls);
	vec3 ink = mix(nightside.rgb, mix(air.rgb, vec3(1.0), 0.57), backlight);
	ink += daystar.rgb * 0.51 * glow_line(dist - 0.64, 0.072);
	return vec4(ink * mist * (0.097 + 0.217 * spray), mist * 0.64);
}
