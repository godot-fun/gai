// A small intaglio seal. The two hand-cut characters 山水 share the
// colour of the sun. Paper shows through the grooves and nicks in the edge.
uniform float impression = 0.0;

float cut(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float u = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(p - a - u * ab);
}

vec4 stamp(vec4 ground, vec2 p, float size, float fibre) {
	if (abs(p.x) > 0.60 || abs(p.y) > 1.03) {
		return ground;
	}
	float grit = noise(p * 8.1 + 32.0);
	p += vec2(0.026 * p.y, -0.026 * p.x) + 0.036 * (grit - 0.5) + 0.021 * (fibre - 0.5);
	float d = max(abs(p.x) - 0.48, abs(p.y) - 0.911);
	float aa = 0.58 / size;
	float body = 1.0 - smoothstep(-aa, aa, d);
	// 山
	float white = cut(p, vec2(-0.012, -0.77), vec2(0.0, -0.19));
	white = min(white, cut(p, vec2(-0.298, -0.637), vec2(-0.307, -0.18)));
	white = min(white, cut(p, vec2(-0.307, -0.18), vec2(0.29, -0.19)));
	white = min(white, cut(p, vec2(0.29, -0.19), vec2(0.30, -0.63)));
	// 水
	white = min(white, cut(p, vec2(0.001, 0.058), vec2(0.009, 0.743)));
	white = min(white, cut(p, vec2(0.009, 0.743), vec2(-0.112, 0.71)));
	white = min(white, cut(p, vec2(-0.326, 0.26), vec2(-0.153, 0.24)));
	white = min(white, cut(p, vec2(-0.153, 0.24), vec2(-0.205, 0.46)));
	white = min(white, cut(p, vec2(-0.205, 0.46), vec2(-0.339, 0.62)));
	white = min(white, cut(p, vec2(0.088, 0.368), vec2(0.29, 0.164)));
	white = min(white, cut(p, vec2(0.022, 0.253), vec2(0.17, 0.54)));
	white = min(white, cut(p, vec2(0.17, 0.54), vec2(0.335, 0.67)));
	body *= smoothstep(0.044 - aa, 0.054 + aa, white);
	body *= smoothstep(0.03, 0.215, fibre + 0.195 * grit - 0.17 * smoothstep(-0.13, -0.008, d));
	float press = smoothstep(0.15, 0.59, impression - p.y * 0.26 + (grit - 0.5) * 0.31);
	vec3 paste = mix(vec3(0.657, 0.102, 0.079), CINNABAR, fibre);
	return glaze(ground, night ? paste * 1.12 : paste, press * body);
}


// The artist's titles are four columns on one square sheet, read from
// left to right in season order. Each character finishes before the next one.
vec4 inscription(vec4 paint, vec2 uv, float fibre, float age) {
	float unit = min(extent.x * 1.27, extent.y);
	if (unit < 260.0 || age < 0.0) {
		return paint;
	}
	float width = unit * 0.046;
	vec2 pos = (uv - title_at) * extent / width;
	if (abs(pos.x) > 0.6 || pos.y < 0.0 || pos.y > 5.12) {
		return paint;
	}
	if (pos.y <= 4.0 && abs(pos.x) < 0.498) {
		vec2 glyph = vec2(float(season) + 0.5 + pos.x, pos.y) / 4.0;
		float lod = max(0.0, log2(float(textureSize(titles, 0).y) / (4.0 * width)) - 0.55);
		float ink = load_ink(titles, glyph, lod);
		float path = pos.y + pos.x * 0.13 + 0.063 * (noise(pos * 11.0) - 0.5);
		float arrival = smoothstep(-0.05, 0.26, age * 3.25 - path);
		vec3 writing = night ? vec3(0.80, 0.847, 0.82) : vec3(0.047, 0.056, 0.054);
		paint = glaze(paint, writing, ink * arrival * (0.85 + 0.15 * fibre));
	}
	if (impression > 0.0) {
		float size = width * 0.526;
		paint = stamp(paint, (pos - vec2(0.008, 4.65)) * width / size, size, fibre);
	}
	return paint;
}
