shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraReprise.gdshaderinc"

// A flock flies through the volume, assembles into an earlier living image,
// then breaks formation. Each moth samples one cell of the other stage.
// No CPU readback, particle state texture or copy of a past screen is needed.
varying flat vec3 pigment;
varying flat vec2 markings;

vec3 stream(int shape, float s, float t, vec3 h, float seed) {
	float a = s * TAU;
	float k = 2.0 + floor(3.97 * seed);
	float v = t * 0.37;
	float strand = floor(h.x * k) / k;
	float lane = strand * TAU;
	vec3 scatter = h.yzx - 0.5;
	vec3 p;
	if (shape == 0) {
		// The apparent crossings are separated in depth by the helix.
		float phase = a * (1.0 + 0.25 * k) + lane + v;
		p = vec3((s - 0.5) * 2.9, 0.187 * cos(a + v), 0.0);
		p.yz += vec2(0.201, 0.416) * axis(phase);
		p += scatter * (0.053 + 0.21 * square(sin(2.0 * a + v)));
	} else if (shape == 1) {
		float knot = k * a + 0.67 * lane + v;
		float r = 0.369 + 0.187 * cos(knot);
		p = vec3(axis(a) * r, sin(knot) * 0.391);
		p += scatter * (0.067 + 0.131 * square(cos(a * 3.0 - v)));
		p.yz = turn(0.37 + 0.57 * sin(v)) * p.yz;
		p.xy = turn(v * 0.49) * p.xy;
	} else if (shape == 2) {
		p = vec3(h.x * 2.93 - 1.465, 0.0, s * 2.39 - 1.372);
		p.y = 0.19 * sin(k * p.x - 2.2 * p.z - v) + 0.17 * cos(6.7 * p.z - 0.74 * v);
		p.y += 0.084 * cos(11.97 * p.x + 4.9 * p.z + 1.39 * v) + 0.067 * scatter.x;
		p.yz = turn(0.29 + 0.16 * sin(v)) * p.yz;
	} else {
		float az = a * 1.267 + lane - v;
		float radius = 0.039 + 0.94 * s;
		p = vec3(axis(az) * radius, 0.43 * sin(az * 2.0 + v) * s);
		p += scatter * (0.043 + 0.358 * s);
		p.yz = turn(0.894 + 0.313 * sin(v * 0.74)) * p.yz;
	}
	return p;
}

void vertex() {
	int id = INSTANCE_ID;
	vec2 cell = vec2(float(id % 256), float(id / 256));
	vec2 map = cell + voyage.z * vec2(5.18, 16.3);
	vec3 h = vec3(hash21(map), hash21(map.yx + 0.7811), hash21(map + 0.457));
	float g = hash21(map.yx - 7.313);
	float speed = 0.038 + h.z * 0.021;
	float t = voyage.x;
	float fraction = voyage.y;
	int path = staging % 4;
	int exit_path = (path + 1 + topography % 3) % 4;
	float s = fract(g + t * speed);
	vec3 p = stream(path, s, t, h, voyage.z);
	if (fraction > 0.4) {
		vec3 q = stream(exit_path, s, t, h, voyage.z);
		p = mix(p, q, smoothstep(0.4, 0.6, fraction));
	}
	float tilt = 0.164 * sin(t * 0.46) + voyage.z * 0.64 - 0.32;
	p.xy = turn(tilt) * p.xy;
	p.x *= mirror_x();
	if (extent.y > 1.1) { p.xy = vec2(p.y, -p.x); }
	p += 0.018 * vec3(cos(1.91 * t + cell.x), sin(2.56 * t + cell.y), cos(1.6 * t + h.x * 62.0));
	float cycle = sin(PI * s);
	float veil = smoothstep(0.0, 0.23, cycle);
	float shine = 0.5 + 0.5 * cos(TAU * s * 2.0 + 2.0 * h.x - t * 0.56);
	vec3 tint = mix(jewel.rgb, air.rgb, smoothstep(0.16, 0.74, shine));
	tint = mix(tint, daystar.rgb, smoothstep(0.647, 0.985, h.x));
	tint *= veil * (0.084 + 0.298 * pow(h.y, 5.0));
	float radius = 0.0031 + 0.00421 * h.z * h.z;
	// A few close flyers keep moving in front of the portrait.
	float near = smoothstep(0.9961, 1.0, h.z);
	float flutter = t * (8.17 + 6.1 * h.x) + TAU * h.y;
	if (near > 0.0) {
		radius += 0.046 * near;
		p.z += 0.361 * near;
		tint *= 1.0 + 1.17 * near;
	}
	vec2 q = (cell + 0.21 + h.xy * 0.58) / vec2(256.0, 128.0) - 0.5;
	if (extent.y > extent.x) { q = q.yx; }
	q *= min(extent, vec2(1.75));
	vec2 times = imprint_times(q);
	float join = smoothstep(times.x - 0.209, times.x, fraction - 0.026 * h.z);
	float leave = smoothstep(times.y, times.y + 0.231, fraction - 0.026 * h.y);
	float formation = join * (1.0 - leave);
	if (formation > 0.0 && echo_kind == IMPRINT) {
		vec3 memory = recall(q) * imprint_aperture(q);
		float lit = smoothstep(0.091, 0.45, peak(memory));
		float z = 0.174 * (lit - 0.5) + 0.076 * (g - 0.5);
		// Counter the perspective of the relief so near and far wings
		// land on the same focal plane, even at the edges of a wide view.
		vec3 dream = vec3(q * (1.0 - z / 1.46), z);
		dream.xy += 0.00078 * axis(flutter * 0.37);
		float hold = formation * echo_weight * (1.0 - near);
		p = mix(p, dream, hold);
		radius = mix(radius, 0.00421 + 0.0025 * h.z + 0.00032 * lit, hold);
		memory *= (0.197 + 0.395 * lit) / (1.0 + 1.11 * peak(memory));
		tint = mix(tint * (1.0 - 0.274 * formation * near), memory * mix(veil, 1.0, hold), hold);
	}
	float depth = 1.46 / max(0.371, 1.46 - p.z);
	float pixels = span * radius * depth;
	float size = max(0.92, pixels);
	float flap = 0.52 + 0.48 * sin(flutter);
	float bank = 1.69 * h.y - 0.817 + 0.46 * cos(0.52 * t + h.z * TAU);
	vec2 local = UV * 2.0 - 1.0;
	local.x *= 0.29 + 0.71 * flap;
	vec2 wing = turn(bank) * local * size;
	pigment = tint * voyage.w * (0.731 + 0.47 * flap) * min(1.0, square(pixels / size));
	markings = vec2(flap, size);
	VERTEX = span * depth * p.xy + wing;
}

void fragment() {
	vec2 p = vec2(abs(UV.x * 2.0 - 1.0), UV.y * 2.0 - 1.0);
	float d = length(p);
	float grain = (1.0 - smoothstep(0.31, 0.96, d)) * 0.86;
	float detail_level = smoothstep(2.1, 6.7, markings.y);
	vec3 light = pigment * grain;
	if (detail_level > 0.0) {
		p.y += p.x * (0.41 * markings.x - 0.243);
		float theta = atan(p.y, p.x + 0.0001);
		vec2 top = turn(0.594) * p;
		top.y += 0.056 * sin(top.x * 5.41);
		vec2 bottom = turn(-0.78) * p;
		float fore = length((top - vec2(0.498, 0.0)) * vec2(1.969, 3.61));
		float aft = length((bottom - vec2(0.338, 0.0)) * vec2(2.77, 4.05));
		float edge = min(fore, aft) + 0.049 * cos(19.0 * theta) * d;
		float body = length(p * vec2(19.1, 2.84));
		float veins = 0.5 + 0.5 * cos(24.0 * theta + 2.7 * d);
		float cell = 1.0 - smoothstep(0.891, 1.024, edge);
		float filigree = exp(-abs(edge - 0.839) * 12.1);
		float spot = length(top - vec2(0.721, -0.038));
		float eyes = exp(-abs(spot - 0.103) * 32.1) + exp(-abs(aft - 0.57) * 17.0);
		vec3 silk = mix(pigment, pigment.brg, 0.72 * smoothstep(0.38, 0.81, d));
		silk *= (0.31 + 0.724 * veins) * cell * smoothstep(0.029, 0.117, spot) + 1.47 * filigree;
		float feeler = abs(p.x - 0.051 - square(p.y + 0.237));
		float filament = exp(-feeler * 63.0) * smoothstep(0.24, 0.46, -p.y) * (1.0 - smoothstep(0.53, 0.71, -p.y));
		silk += daystar.rgb * peak(pigment) * (2.07 * exp(-body) + 0.913 * eyes + filament + 0.38 * exp(-d * 3.13));
		light = mix(light, silk, detail_level);
	}
	COLOR = vec4(light, 0.0);
}
