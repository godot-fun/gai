vec4 aqueduct(vec2 p, float count, vec2 aa) {
	float along = p.x * count;
	float x = repeat_center(p.x, count);
	float y = p.y;
	float dx = aa.x * count;
	float stone_w = 0.366;
	float curve = length(vec2(x, max(0.0, y - 0.441) * 1.176));
	float arch = stone_w - curve;
	float ledge = y - 0.942;
	float mask = cover(max(arch, ledge), aa.y);
	vec2 brick = vec2(along * 10.3, y * 21.0);
	brick.x += 0.5 * mod(floor(brick.y), 2.0);
	float block = hash21(floor(brick));
	float mortar = max(stroke(repeat_center(brick.x - 0.5, 1.0), 0.074, dx * 8.1), stroke(repeat_center(brick.y - 0.5, 1.0), 0.07, aa.y * 21.0));
	float radial = atan(y - 0.441, x + 0.00001) * 8.6;
	float cap = cover(abs(arch + 0.038) - 0.037, aa.y) * smoothstep(0.43, 0.46, y);
	float bevel = 0.68 + 0.32 * cos(5.7 * radial);
	float buttress = smoothstep(0.414, 0.439, abs(x)) * cover(y - 0.872, aa.y);
	float grain = noise(p * vec2(510.0, 123.0));
	vec3 granite = mix(nightside.rgb, air.rgb, 0.073 + 0.23 * block);
	granite *= (0.063 + 0.052 * grain - 0.021 * mortar + buttress * 0.083) * (0.74 + 0.27 * sign(x) * buttress);
	granite += daystar.rgb * (0.067 * cap * bevel + 0.036 * block + 0.034 * buttress);
	vec3 color = granite * mask;
	float rim = filament(arch, 0.006, dx);
	float cornice = filament(y - 0.89, 0.009, aa.y) + 0.63 * filament(y - 0.858, 0.006, aa.y);
	float pier = filament(abs(x) - 0.438, 0.009, dx) * cover(y - 0.871, aa.y);
	float shine = 0.073 + 0.129 * (0.5 + 0.5 * sin(along * 9.0 - voyage.x * 1.13));
	color += mix(air.rgb, daystar.rgb, 0.57) * (rim * 0.28 + shine * cornice + 0.084 * pier);
	float fence = stroke(repeat_center(along, 17.0), 0.079, dx * 17.0) * cover(abs(y - 0.952) - 0.029, aa.y);
	float rail = stroke(y - 0.979, 0.008, aa.y);
	mask = max(mask, max(fence, rail));
	color += mix(air.rgb, daystar.rgb, 0.24) * (rail * 0.31 + 0.069 * fence);
	vec2 light = vec2(abs(x) - 0.5, (y - 0.794) * 0.92);
	color += streetlight(light, dx) * 1.43 + daystar.rgb * 0.136 * glow_line(length(light), 0.16);
	return vec4(color, mask);
}

// Arched lancet windows and slate roofs at different scales, from the
// silhouettes on a distant promontory to towers almost over the camera.
vec4 keep(vec2 p, float seed, vec2 aa) {
	float x = abs(p.x);
	float y = p.y;
	float f = step(0.44, seed);
	float half_width = 0.547 + 0.082 * f;
	float eaves = 0.68 + 0.074 * f;
	float shaft = max(x - half_width, y - eaves);
	float roof = max(y - 0.936 + x * (0.284 + 0.072 * (1.0 - f)), eaves - y);
	float collar = box_distance(vec2(x, 4.1 * (y - eaves)), vec2(0.776, 0.147));
	float d = min(min(shaft, roof), collar);
	float mask = cover(d, aa.y);
	vec2 cell = vec2(repeat_center(p.x, 2.49), repeat_center(y, 6.08));
	float window = max(abs(cell.x) - 0.193, abs(cell.y) - 0.32 + 0.41 * abs(cell.x));
	float glow = 0.13 + 0.61 * hash21(floor(vec2(2.49 * p.x, 6.08 * y) + 0.5) + seed * 26.0);
	float lights = cover(window, aa.x) * cover(y - eaves, aa.y);
	float frame = filament(window, 0.043, aa.x) * cover(y - eaves, aa.y);
	float masonry = noise(floor(vec2(8.91 * p.x, 53.0 * y)));
	float face = 0.09 + 0.37 * smoothstep(-0.3, 0.53, p.x);
	vec3 color = mix(nightside.rgb, air.rgb, face) * (0.063 + 0.067 * masonry);
	color += flame_color(0.47) * (lights * glow + 0.11 * frame);
	color = mix(color, mix(air.rgb, jewel.rgb, 0.48) * (0.037 + 0.13 * face), cover(roof, aa.y));
	color *= mask;
	color += mix(daystar.rgb, air.rgb, 0.26) * filament(d, 0.007, aa.y) * 0.41;
	color += daystar.rgb * 0.63 * filament(x, 0.021, aa.x) * cover(abs(y - 0.931) - 0.054, aa.y);
	color += streetlight(vec2(p.x, 4.51 * (p.y - 0.964)), aa.x);
	float fog = 0.66 + 0.24 * smoothstep(0.021, 0.46, y);
	color *= subject == ARCADES ? fog : fog * 0.49;
	color += air.rgb * 0.038 * mask;
	return vec4(color, mask);
}

vec4 flying_buttress(vec2 p, float seed, vec2 aa) {
	float x = abs(p.x);
	float y = p.y;
	float curve = length(vec2(x + 0.23, 1.84 * max(0.0, y - 0.271)));
	float arch = 1.032 - curve;
	float crest = 0.957 - 0.14 * x;
	float body = cover(max(arch, y - crest), aa.x);
	float buttress = cover(0.864 - x, aa.x) * cover(y - 0.861 + 0.31 * abs(x - 0.927), aa.y);
	float mask = max(body, buttress);
	float ribs = filament(arch, 0.009, aa.x) + filament(arch + 0.054, 0.006, aa.y);
	float capitals = filament(abs(y - 0.32) - 0.024, 0.004, aa.y);
	float pillars = 0.059 * square(cos(x * 64.0)) + 0.073 * square(cos(x * 127.0));
	float grid = noise(floor(p * vec2(34.0, 71.0)));
	vec3 hue = mix(air.rgb, jewel.rgb, 0.51 + 0.46 * sin(seed * 4.1 + voyage.x * 0.46));
	vec3 stone = nightside.rgb * (0.041 + 0.037 * grid) + air.rgb * 0.018;
	vec3 color = mask * (stone + hue * (pillars * buttress + 0.12 * capitals));
	color += daystar.rgb * (0.34 * ribs + 0.21 * filament(y - crest, 0.005, aa.y));
	vec2 stained = vec2(x, (y - 0.883) * 1.86);
	float a = atan(stained.y, stained.x + 0.000001);
	float r = length(stained);
	float petal = 0.076 + 0.029 * cos(8.0 * a + voyage.x * 0.32);
	color += hue * cover(r - petal, aa.x) * 0.61;
	color += daystar.rgb * (0.41 * filament(r - petal, 0.006, aa.x) + 0.62 * filament(r - 0.116, 0.006, aa.x));
	return vec4(color, mask);
}
