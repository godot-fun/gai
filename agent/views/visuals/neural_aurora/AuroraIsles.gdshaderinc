// An island is cut from strata in local coordinates. Far islands drift
// against the nearer ones. Cascades trail behind the motion of their lip.
vec4 island(vec2 p, float seed, float depth, bool in_air, vec2 aa) {
	vec2 uv = vec2(p.x * 4.1 + seed * 27.1, p.y * 2.4);
	float crag = turbulence(uv * vec2(1.77, 1.04) + 13.71);
	float spine = turbulence(uv * vec2(5.87, 0.91) + crag * 3.1);
	float ledge = turbulence(uv * vec2(12.9, 7.91));
	float pebble = noise(uv * vec2(69.0, 37.11));
	float y = p.y;
	float x = abs(p.x);
	float crown = 0.75 + (crag - 0.42) * 0.33 + 0.052 * ledge;
	float lip = in_air ? crown - 0.19 * square(x) : crown * (1.0 - 0.98 * pow(x, 1.63));
	float face = x - 0.97;
	if (in_air) {
		float taper = pow(y, 0.67);
		face = x - (1.12 * taper + 0.47 * (crag - 0.6) + 0.34 * (spine - 0.43));
		face += 0.122 * (1.0 - ledge);
	}
	float d = max(face, y - lip);
	float mask = cover(d, aa.x);
	float sunward = smoothstep(-0.63, 0.87, p.x + 0.76 * (crag - 0.41));
	vec3 cliff = mix(nightside.rgb, air.rgb, 0.053 + 0.46 * sunward);
	cliff *= (0.046 + 0.16 * square(spine)) * (0.46 + 0.46 * ledge + pebble * 0.61);
	cliff += mix(air.rgb, daystar.rgb, sunward) * square(spine) * square(crag) * 0.38;
	float grass = smoothstep(-0.146, -0.018, y - lip + 0.1 * (ledge - 0.45));
	vec3 jade = mix(vec3(0.026, 0.64, 0.43), daystar.rgb, 0.18 + 0.41 * crag);
	cliff = mix(cliff, jade * (0.034 + 0.16 * square(pebble) + 0.091 * sunward), grass);
	vec3 glow = mix(air.rgb, daystar.rgb, 0.86 * sunward);
	cliff += glow * (1.0 - depth) * 0.146;
	float strata = filament(d, 0.009, aa.x) * (0.044 + 0.38 * square(ledge));
	float gems = smoothstep(0.62, 0.79, pebble * spine);
	return vec4((cliff + daystar.rgb * gems * 0.48) * mask + glow * strata, mask);
}

vec4 cascade(vec2 p, float seed, float depth, vec2 aa) {
	float t = voyage.x;
	float u = 1.0 - p.y;
	float wind = 0.38 * sin(t * 1.4 - 4.1 * u + seed * 17.1) * u * u;
	float x = p.x - wind;
	float spray = turbulence(vec2(x * 3.1 + seed, u * 2.86 - 2.1 * t));
	float ripple = turbulence(vec2(x * 17.1 + spray, u * 7.0 - 6.14 * t));
	float flow = (0.13 + 0.32 * p.y) * (0.46 + 1.47 * ripple);
	float column = glow_line(x, 0.21 + 0.21 * u);
	float foam = smoothstep(0.38, 0.72, spray * 0.37 + 0.79 * ripple);
	float mist = glow_line(x, 0.48) * glow_line(p.y - 0.19, 0.191);
	float droplets = noise(vec2(x * 74.0, u * 172.0 - t * 114.0));
	float glitter = smoothstep(0.81, 0.99, droplets);
	float ink = flow * column * (0.18 + 0.71 * foam + 0.67 * glitter) + mist * spray * 0.26;
	ink *= smoothstep(0.0, 0.39, p.y) * (1.0 - smoothstep(0.93, 1.0, p.y));
	ink *= 1.0 - smoothstep(0.7, 1.0, abs(p.x));
	vec3 pigment = mix(air.rgb, vec3(0.67, 0.98, 1.0), 0.18 + 0.31 * foam);
	return vec4(pigment * ink * depth * 1.77, 0.1 * ink);
}

vec4 lighthouse(vec2 p, float seed, vec2 aa) {
	float y = p.y;
	float x = abs(p.x);
	float radius = 0.631 - 0.396 * y;
	float wall = cover(x - radius, aa.x) * cover(y - 0.721, aa.y);
	float bands = step(0.5, fract(4.136 * y + 0.21));
	float glare = smoothstep(0.087, 0.91, 0.61 + p.x * 0.91);
	float grain = noise(vec2(p.x * 31.0, y * 211.0));
	vec3 white = mix(air.rgb * 0.27, vec3(1.0, 0.91, 0.74), glare);
	vec3 red = mix(vec3(0.37, 0.035, 0.047), vec3(0.91, 0.086, 0.017), glare);
	if (variant_id == 3 || variant_id == 5) {
		red = jewel.rgb;
	}
	vec3 paint = mix(white, red, bands) * (0.53 + grain * 0.19);
	paint *= 0.36 + 0.48 * sqrt(max(0.0, 1.0 - square(x / radius)));
	float trim = filament(x - radius, 0.012, aa.x) * cover(y - 0.719, aa.y);
	vec2 pane = vec2(p.x - 0.041, repeat_center(y - 0.054, 6.03));
	float port = box_distance(pane, vec2(0.066, 0.134));
	paint = mix(paint, flame_color(0.67) * 0.81, cover(port, aa.x));
	paint += daystar.rgb * 0.11 * filament(port, 0.021, aa.x);
	vec3 color = paint * wall + mix(air.rgb, daystar.rgb, glare) * trim * 0.19;
	// Lantern room, gallery, copper roof and weather vane.
	float deck = box_distance(vec2(x, (y - 0.727) * 4.3), vec2(0.711, 0.058));
	float cage = box_distance(vec2(x, (y - 0.796) * 4.3), vec2(0.412, 0.269));
	float roof = max(y - 0.934 + x * 0.141, 0.851 - y) * 4.3;
	float rail = max(abs(y - 0.769) - 0.005, x - 0.659);
	rail = min(rail, max(abs(repeat_center(p.x, 9.0)) - 0.093, max(x - 0.68, abs(y - 0.749) - 0.024)));
	float cap = min(min(deck, roof), min(cage, rail));
	float top = cover(cap, aa.x * 0.58);
	float bars = stroke(repeat_center(p.x, 4.73), 0.061, aa.x * 4.73);
	vec3 metal = nightside.rgb * 0.087 + flame_color(0.45) * 0.061 * glare;
	float light = (0.24 + 0.64 * square(cos(1.13 * voyage.x))) * (1.0 - 0.89 * bars);
	metal += daystar.rgb * light * cover(cage + 0.017, aa.x);
	color = mix(color, metal, top);
	color += daystar.rgb * 0.28 * filament(min(deck, roof), 0.009, aa.x);
	color += daystar.rgb * 0.61 * filament(x, 0.014, aa.x) * cover(abs(y - 0.951) - 0.031, aa.y);
	color += streetlight(vec2(p.x * 0.46, (y - 0.803) * 2.39), aa.x);
	return vec4(color, max(wall, top));
}

// Rotating shaft seen nearly edge-on. The lit trail collapses in projection
// as the lens points towards us and its flare briefly blooms instead.
vec4 searchlight(vec2 p, float seed) {
	float angle = voyage.x * 1.13 + seed * TAU;
	float reach = cos(angle);
	float along = p.x * sign(reach);
	float y = p.y - 0.5 + along * (0.099 + 0.16 * sin(angle));
	float far = smoothstep(0.0, 0.053, along) * (1.0 - smoothstep(0.013, abs(reach) + 0.017, along));
	float shaft = glow_line(y, 0.026 + 0.233 * abs(p.x));
	float haze = turbulence(p * vec2(7.51, 4.81) - voyage.x * 0.174);
	float r = length(vec2(p.x, (p.y - 0.5) * 0.232));
	float blaze = 0.094 + 0.69 * pow(max(0.0, sin(angle)), 16.0);
	float cone = far * shaft * (0.07 + 0.41 * haze);
	float glint = filament(p.y - 0.5, 0.009, 0.001) * exp(-abs(p.x) * 7.31);
	glint += 1.51 * exp(-r * 29.1) + 0.18 * exp(-r * 7.51);
	return vec4(mix(daystar.rgb, vec3(1.0, 0.83, 0.51), 0.63) * (cone + glint * blaze), 0.0);
}
