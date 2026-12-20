shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"

const int FUNGUS = 1;
const int KELP = 2;
const int CORAL = 3;
const int BUBBLE = 4;

varying flat float seed;
varying flat float parallax;
varying flat int shape;
varying flat vec2 aa;
varying vec2 plane;
varying flat vec3 pigment;

void vertex() {
	float i = float(INSTANCE_ID);
	float t = voyage.x;
	seed = hash21(vec2(i + 2.46, 17.37 * voyage.z));
	float k = hash21(vec2(i + 61.0, 17.46 * voyage.z + 7.16));
	float r = hash21(vec2(i + 0.19, 36.27 * voyage.z + 1.77));
	float depth = 0.22 + 0.78 * min(i / 125.0, 1.0);
	float swing = sin(1.4 * t + 8.16 * k);
	shape = FUNGUS;
	float x = (k - 0.5) * 2.66;
	float h = 0.051 + (0.036 + 0.43 * pow(seed, 3.64)) * depth;
	float floor_y = (0.149 + 0.211 * depth + 0.14 * r) * scale_y();
	float w = h * (0.48 + 0.49 * r);
	if (subject == REEF) {
		shape = seed > 0.42 ? KELP : CORAL;
		h = 0.139 + depth * (0.178 + 0.29 * r);
		w = h * (shape == KELP ? 0.47 : 0.77);
	} else if (r > 0.72) {
		shape = KELP;
		w = h * 0.42;
	}
	if (INSTANCE_ID >= 106 && INSTANCE_ID < 110) {
		float side = mod(i, 2.0) < 1.0 ? -1.0 : 1.0;
		x = side * (i >= 108.0 ? 0.316 + 0.13 * r : 0.644 + 0.11 * k) * min(1.0, extent.x * 0.64);
		h = (i >= 108.0 ? 0.524 : 0.686) + 0.153 * seed;
		w = (0.57 + 0.29 * k) * h;
		floor_y = 0.356;
		shape = subject == GROVE ? FUNGUS : CORAL;
	}
	vec2 local = vec2(UV.x - 0.5, UV.y - 1.0);
	if (i >= 126.0) {
		shape = BUBBLE;
		float f = fract(0.083 * t * (0.66 + r) + 9.73 * seed);
		floor_y = (0.51 - f) * extent.y - shoreline();
		x = (k - 0.5) * (extent.x + 0.16) + 0.044 * swing;
		h = 0.009 + 0.072 * pow(r, 4.0);
		w = h;
		depth = 0.32 + 0.67 * r;
	}
	parallax = depth;
	plane = local * vec2(2.0, -1.0);
	vec2 size = vec2(w, h) * (shared_stage ? 0.724 : 1.0);
	vec2 v = size * local;
	vec2 pos = vec2(x, floor_y) + v;
	float sway = shape == CORAL ? 0.011 : (shape == KELP ? 0.143 : 0.039);
	pos.x += swing * sway * h * square(plane.y);
	pos.y += (0.12 + 0.18 * depth) * (extent.y - 1.0);
	vec3 warm = mix(vec3(1.0, 0.026, 0.163), daystar.rgb, k);
	pigment = mix(mix(air.rgb, vec3(0.023, 0.91, 0.61), r), warm, smoothstep(0.34, 0.74, seed));
	if (shape == FUNGUS && depth > 0.84) {
		pigment = mix(jewel.rgb, daystar.rgb, seed * 0.71);
	}
	aa = vec2(2.0, 1.0) / max(vec2(1.0), span * size * mix(1.0, approach(), depth));
	VERTEX = project_point(pos, depth) * span;
}

vec4 mushroom(vec2 p) {
	float v = p.y;
	float x = p.x + (0.124 * seed + 0.034) * sin(v * 6.27 + 1.1 * seed);
	float width = 0.061 + 0.136 * pow(abs(v - 0.413) * 1.51, 2.14);
	float stem = cover(abs(x) - width, aa.x) * cover(v - 0.696, aa.y);
	float fibres = square(cos(x * 93.1 + 4.1 * v));
	vec3 ivory = mix(air.rgb, vec3(0.86, 0.96, 1.0), 0.52);
	float light = square(smoothstep(0.051, 0.77, v));
	vec3 body = (0.21 + 0.73 * light) * (0.061 + 0.081 * fibres + 0.146 * smoothstep(-0.13, 0.07, x)) * ivory;
	float a = x / (0.664 + 0.119 * seed);
	float edge = 0.687 + 0.018 * sin(a * 5.6 + 4.0 * seed) - 0.013 * a * a;
	float u = sqrt(max(0.0, 1.0 - a * a));
	float roof = edge + (0.126 + 0.11 * seed) * u;
	float underside = edge - 0.063 * u;
	float d = max(max(v - roof, underside - v), abs(a) - 1.0);
	float cap = cover(d, aa.y);
	float gill = square(cos(57.91 * a / max(0.29, 1.0 + 5.7 * (v - edge))));
	float lamps = 0.47 + 0.18 * sin(voyage.x * 2.7 + 31.6 * seed + x * 3.7);
	float gloss = min(1.0, (v - edge) / max(0.014, roof - edge));
	vec2 uv = vec2(asin(clamp(a, -1.0, 1.0)) * 6.71, (v - edge) * 21.7);
	float dots = hash21(floor(uv) + seed * 3.76);
	float r = length(fract(uv) - 0.5);
	float spores = cover(r - 0.23 * square(dots), aa.y * 9.6);
	vec3 color = pigment * (0.151 + 0.21 * square(gloss) + 0.12 * u);
	color += ivory * (0.71 * spores + 0.047 * glow_line(r, 0.21));
	color = mix(color, pigment * (0.094 + 0.463 * gill + 0.33 * lamps) + daystar.rgb * 0.19 * u, cover(v - edge, aa.y));
	float emission = glow_line(v - edge, 0.039) * cover(abs(a) - 1.0, aa.x);
	vec3 glow = mix(pigment, vec3(1.0), 0.29) * emission * lamps;
	glow += pigment * 0.39 * glow_line(d, 0.047);
	glow += ivory * 0.39 * filament(d, 0.007, aa.y);
	return vec4(body * stem * (1.0 - cap) + color * cap + glow, max(stem, cap));
}

vec4 fern(vec2 p) {
	float t = voyage.x;
	float y = p.y;
	float x = p.x + 0.163 * sin(6.74 * y + t * 1.17 + 5.11 * seed);
	float stem = filament(x, 0.057 * (1.08 - y), aa.x);
	float n = 7.0 + floor(seed * 6.0);
	float index = floor(y * n);
	float side = mod(index, 2.0) == 0.0 ? 1.0 : -1.0;
	float u = side * x / (0.679 * sqrt(max(0.001, 1.0 - y)));
	float v = fract(y * n) - 0.129 - 0.647 * u;
	float width = 0.239 * sin(PI * clamp(u, 0.0, 1.0));
	float d = max(abs(v) - width, max(-u, u - 1.0));
	float mask = cover(d, aa.y * n);
	float vein = filament(v, 0.026, aa.y * n) * mask;
	float jade = 0.67 + 0.29 * sin(11.4 * y - 2.34 * t + seed);
	vec3 color = pigment * jade * (0.36 * stem + 0.18 * mask + 0.61 * vein);
	color += mix(air.rgb, daystar.rgb, y) * filament(d, 0.023, aa.y * n) * 0.31;
	return vec4(color, max(mask, stem));
}

// A forked sea fan. Each side branch uses its own local coordinates so
// that growth, stem thickness and the glowing tips never slip apart.
vec4 fan(vec2 p) {
	float t = voyage.x;
	float v = p.y;
	float x = p.x - 0.041 * sin(13.31 * v + 9.61 * seed);
	float d = max(abs(x) - 0.049 * (1.0 - v), v - 0.91);
	float tips = length(vec2(x, v - 0.903));
	for (int i = 0; i < 9; i++) {
		float j = float(i);
		float height = 0.129 + 0.069 * j;
		float spread = 0.67 - 0.04 * j + 0.089 * seed;
		float sign_x = i % 2 == 0 ? 1.0 : -1.0;
		vec2 u = vec2(sign_x * x, v - height);
		vec2 end = vec2(spread, 0.186 + 0.026 * cos(8.2 * seed + j));
		float f = clamp(u.x / spread, 0.0, 1.0);
		u.y -= 0.023 * sin(12.42 * f + j) * sin(PI * f);
		d = min(d, segment(u, vec2(0.0), end) - 0.019 * (1.17 - f));
		tips = min(tips, length(u - end));
		for (int k = 0; k < 3; k++) {
			float g = 0.289 + 0.281 * float(k);
			vec2 a = g * end;
			vec2 b = a + vec2(0.026 * cos(j + seed * 6.21), 0.123 - 0.047 * g);
			d = min(d, segment(u, a, b) - 0.009);
			vec2 branch = b + vec2(0.082, 0.051);
			d = min(d, segment(u, b - vec2(0.0, 0.034), branch) - 0.005);
			tips = min(tips, length(u - branch));
			tips = min(tips, length(u - b));
		}
	}
	float s = 0.58 + 0.41 * sin(t * 1.81 - p.x * 7.32 + 18.47 * p.y);
	float mask = cover(d, aa.y);
	vec3 color = pigment * (0.162 * mask + (0.061 + 0.13 * s) * glow_line(d, 0.021));
	color += mix(daystar.rgb, vec3(1.0), 0.31) * glow_line(tips, 0.011) * (0.23 + 0.53 * s);
	return vec4(color, mask);
}

void fragment() {
	vec4 art;
	if (shape == FUNGUS) {
		art = mushroom(plane);
	} else if (shape == CORAL) {
		art = fan(plane);
	} else if (shape == KELP) {
		art = fern(plane);
	} else {
		vec2 q = vec2(plane.x, 2.0 * plane.y - 1.0);
		float d = length(q);
		float rim = filament(d - 0.71, 0.043, aa.x);
		float reflection = glow_line(length(q - vec2(0.39, 0.441)), 0.14);
		vec3 pearl = mix(air.rgb, vec3(1.0), reflection) * (0.23 * rim + 0.56 * reflection);
		if (subject == GROVE) {
			pearl = pigment * glow_line(d, 0.27) * (0.41 + 0.32 * sin(voyage.x + 47.3 * seed));
		}
		art = vec4(pearl, 0.0);
	}
	if (shape != BUBBLE) {
		art.rgb *= 1.0 - smoothstep(0.932, 0.999, max(abs(plane.x), plane.y));
		art.rgb *= smoothstep(0.0, 0.132, plane.y);
		art.rgb *= shape == FUNGUS ? 0.57 : 0.61;
	}
	art.rgb *= square(0.17 + 0.91 * parallax);
	COLOR = vec4(radiance(art.rgb * (shared_stage ? 0.584 : 1.0), FRAGCOORD.xy), art.a * 0.91);
}
