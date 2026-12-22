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


// Each row holds a short list of brush segments. Read only the glyph whose
// ink is still wet. Earlier letters settle to the unmodified title plate.
uniform sampler2D pen : filter_nearest, repeat_disable;

float hand(vec2 pos, float age, float fibre) {
	int row = pos.y < 1.218 ? 0 : (pos.y < 2.105 ? 1 : (pos.y < 2.993 ? 2 : 3));
	float time = age * 2.97 - float(row);
	if (time <= 0.0 || time >= 1.09) {
		return step(0.01, time);
	}
	float top = row == 0 ? 0.261 : (row == 1 ? 1.291 : (row == 2 ? 2.172 : 3.051));
	vec2 q = vec2(pos.x * 1.238 + 0.50, (pos.y - top) / 0.828);
	int count = int(texelFetch(pen, ivec2(0, row), 0).r * 255.0 + 0.5);
	float best = 100.0;
	float start = 1.0;
	for (int i = 0; i < 36; i++) {
		if (i >= count) {
			break;
		}
		vec4 piece = texelFetch(pen, ivec2(i + 1, row), 0);
		vec2 path = piece.zw - piece.xy;
		float u = clamp(dot(q - piece.xy, path) / max(dot(path, path), 0.0001), 0.0, 1.0);
		vec2 offset = q - mix(piece.xy, piece.zw, u);
		// At a crossing, the first stroke owns the wet edge.
		float cost = dot(offset, offset) + float(i) * 0.00028;
		if (cost < best) {
			best = cost;
			start = (float(i) + u) / float(count);
		}
	}
	float progress = time - start + 0.027 * (fibre - 0.5);
	float ink = smoothstep(-0.083, 0.096, progress);
	return max(ink, smoothstep(0.89, 1.08, time));
}

// The original writing occupies a quarter of the short edge. In the app
// the first bubble can start a little higher. Probe the blank paper under
// the whole column so every glyph and the seal move together as a unit.
float occupancy(vec2 screen) {
	return paper_coverage(textureLod(page, screen, 3.0).rgb);
}

// Each title atlas contains four vertical inscriptions, read left to right.
// Each character finishes before the next one.
uniform int title_column = 0;
vec4 inscription(vec4 paint, vec2 uv, float fibre, float age, vec2 corner, vec2 span) {
	float unit = min(extent.x * 1.27, extent.y);
	if (unit < 260.0 || age < 0.0) {
		return paint;
	}
	float width = unit * 0.046;
	if (abs(uv.x - title_at.x) * extent.x > width * 0.6 || uv.y > 0.38) {
		return paint;
	}
	vec2 anchor = title_at;
	vec2 first = corner + title_at * span;
	vec2 em = vec2(0.0, span.y * width / extent.y);
	float compact = max(occupancy(first + 3.41 * em), occupancy(first + 4.73 * em));
	compact = max(compact, occupancy(first + 2.41 * em));
	anchor.y = mix(anchor.y, 0.023, compact);
	width *= mix(1.0, 0.764, compact);
	vec2 pos = (uv - anchor) * extent / width;
	if (abs(pos.x) > 0.6 || pos.y < 0.0 || pos.y > 5.12) {
		return paint;
	}
	if (pos.y <= 4.0 && abs(pos.x) < 0.485) {
		vec2 glyph = vec2(float(title_column) + 0.5 + pos.x, pos.y) / 4.0;
		float lod = max(0.0, log2(float(textureSize(titles, 0).y) / (4.0 * width)) - 0.55);
		float ink = load_ink(titles, glyph, lod);
		float reveal = age >= 1.38 ? 1.0 : hand(pos, age, fibre);
		vec3 writing = night ? vec3(0.80, 0.847, 0.82) : vec3(0.047, 0.056, 0.054);
		paint = glaze(paint, writing, ink * reveal * (0.85 + 0.15 * fibre));
	}
	if (impression > 0.0) {
		float size = width * 0.526;
		paint = stamp(paint, (pos - vec2(0.008, 4.65)) * width / size, size, fibre);
	}
	return paint;
}
