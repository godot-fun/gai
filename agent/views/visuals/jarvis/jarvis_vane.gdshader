shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "jarvis_metal.gdshaderinc"

// 0 iris, 1 armor, 2 circular inlays, 3 liquid mantle, 4 gimbal.
uniform int piece;
uniform float count;
uniform bool outer;

varying vec3 world;
varying float sector;
varying float liquid;

float crown(float x) {
	return sqrt(max(0.0, 1.0 - sq(2.0 * x - 1.0)));
}

// This displaced surface emerges between the plates. A droplet rises from
// the equator once per local pulse and sinks back under the next plate.
float tide(float a, float b) {
	float t = motion.y * 0.74;
	float n = sin(a * 5.0 + b * 4.0 - 1.25 * t) + sin(b * 8.0 - a * 4.0 + t);
	float d = a * 6.0 + 1.65 * sin(2.0 * b - t) + t * 1.8;
	float lift = exp2(-4.5 * (1.0 - cos(d)) - 8.0 * sq(b - 0.38 - 0.35 * sin(t)));
	return (0.028 * n + 0.14 * lift + 0.014 * sin(a * 14.0 - b * 7.0 + d)) * max(0.0, cos(b));
}

vec3 part_position(vec2 uv, float id) {
	float u = uv.x;
	float v = uv.y;
	float t = motion.y;
	float pitch = TAU / count;
	float angle = id * pitch;
	float idle = 1.0 - form.w;
	float radius;
	float z;
	if (piece == 0) {
		// One end of each overlapping blade slides on the inner cam.
		float closing = smoothstep(0.19, 0.94, form.w) * (1.0 - abs(behavior.z));
		closing = max(closing, 1.0 - smoothstep(0.104, 0.356, deployment));
		float aperture = mix(0.396 + optics.y * 0.166, 0.043, closing);
		radius = mix(aperture, 0.765, u);
		angle += (0.014 + 1.20 * v) * pitch - t * 0.22 + optics.y * 0.49;
		angle += 0.87 * u - 0.28 * u * u + 0.11 * u * (1.0 - optics.y);
		z = 0.574 - 0.244 * u * u + 0.043 * v + 0.014 * crown(v);
		z -= 0.035 * bell((u - 1.0) * 20.0) + 0.014 * bell(u * 33.0);
		// Ride above the convex lens as a manual stop closes the shutter.
		float glass = LENS_OFFSET + 0.014 + sqrt(max(0.0, sq(LENS_RADIUS) - sq(radius)));
		z = max(z, glass + 0.048 * v);
	} else if (piece == 1) {
		float deploy = smoothstep(0.19, 0.53, deployment);
		float open = idle * (0.21 + 0.15 * sin(t * 1.8 + 2.0 * pitch * id) + 0.51 * form.z);
		float fault = smoothstep(0.21, 0.88, form.w) * max(0.0, -behavior.z);
		open += fault * (0.41 + 1.06 * sq(sin(3.0 * angle)));
		open += 0.83 * (1.0 - deploy) + 0.15 * activity.w + 0.34 * abs(optics.z);
		float b = 0.73 - u * 1.48;
		float span = 0.925 - 0.12 * open - 0.23 * sq(2.0 * u - 1.0);
		angle += (0.5 + (v - 0.5) * span) * pitch + 0.40 * u + 0.15 * t;
		float bevel = 0.025 * crown(v) + 0.022 * crown(u) - 0.006 * bell((v - 0.50) * 12.0);
		float bulge = 0.854 + 0.044 * open + bevel + 0.017 * sin(PI * u);
		radius = bulge * cos(b) + 0.021 * cos(TAU * u);
		z = 0.71 * sin(b) + 0.041 * open - 0.022 * (1.0 - crown(v));
		radius *= 0.83 + 0.17 * deploy;
	} else if (piece == 2) {
		float big = step(1.5, id);
		angle = TAU * u + (id - 1.3) * t * 0.4;
		float ring_r = id < 0.5 ? 0.642 : (id < 1.5 ? 0.678 : 0.935);
		float ring_z = id < 0.5 ? 0.539 : (id < 1.5 ? 0.523 : 0.071);
		float section = (id < 0.5 ? 0.013 : 0.018) * (1.0 - big * 0.25);
		radius = ring_r + section * cos(TAU * v);
		z = ring_z + section * sin(TAU * v);
	} else if (piece == 3) {
		angle = TAU * u;
		float b = (v - 0.5) * PI;
		float displacement = tide(angle, b) * (0.64 + 0.45 * form.z + 0.31 * activity.w);
		radius = (0.842 + displacement) * cos(b);
		z = (0.59 + displacement) * sin(b) - 0.15;
	} else {
		float assemble = smoothstep(0.34, 0.73, deployment);
		float span = outer ? 0.61 : 0.83;
		float cap = 0.45 + 0.55 * smoothstep(0.0, 0.06, min(u, 1.0 - u));
		angle += (u * span + 0.06 * (1.0 - assemble)) * pitch;
		float band = outer ? 1.145 : 1.035;
		radius = band + cap * (outer ? 0.015 : 0.025) * cos(TAU * v);
		z = cap * (outer ? 0.041 : 0.057) * sin(TAU * v);
		radius *= 0.34 + 0.66 * assemble;
	}
	return vec3(radius * polar(angle), z);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 p = part_position(UV, id);
	vec3 du = part_position(UV + vec2(0.00032, 0.0), id) - p;
	vec3 dv = part_position(UV + vec2(0.0, 0.00032), id) - p;
	NORMAL = safe_unit(cross(du, dv) * 1e5);
	sector = id;
	liquid = piece == 3 ? tide(TAU * UV.x, PI * (UV.y - 0.5)) : 0.0;
	VERTEX = p * optics.x;
	world = mat3(MODEL_MATRIX) * VERTEX;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = motion.y;
	vec3 n = normalize(NORMAL);
	if (dot(VIEW, n) < 0.0) { n = -n; }
	float warm = 0.0;
	float roughness = 0.16;
	float gain = 0.96;
	vec3 shine = vec3(0.0);
	float bias = 0.5 + 0.5 * cos(sector * TAU / count * 3.0 - 0.49 * t);
	float pulse = 0.24 + 0.76 * sq(bias);
	vec3 neon = mix(primary.rgb, ICE, 0.22 + 0.22 * pulse);
	float edge = min(v, 1.0 - v);
	float gate = smoothstep(0.04, 0.18, u) * (1.0 - smoothstep(0.70, 0.88, u));
	float fillet = stripe(edge - 0.084, 0.029);
	if (piece == 0) {
		float highlight = stripe(v - 0.92, 0.028);
		float shade = 0.33 + 0.67 * smoothstep(0.16, 0.74, v);
		gain = (0.57 + 0.42 * v) * shade * (1.0 - 0.48 * u);
		gain += highlight * 0.87 + 0.22 * stripe(v - 0.78, 0.009) * detail;
		gain *= 1.0 - 0.65 * stripe(v - 0.64, 0.032);
		shine = neon * (0.35 + 0.95 * pulse) * stripe(u - 0.038, 0.027);
		shine += primary.rgb * highlight * (0.27 + pulse * 0.22) * (1.0 - u);
		shine += ICE * (stripe(u - 0.086, 0.005) * 0.32 + 0.28 * fillet * (1.0 - u));
		warm = 0.21 + 0.27 * pulse;
	} else if (piece == 1) {
		roughness = 0.09;
		float lip = stripe(u - 0.052, 0.025);
		float groove = stripe(edge - 0.17, 0.031);
		float slot = stripe(v - 0.50, 0.108) * gate;
		float collar = smoothstep(0.085, 0.093, u) * (1.0 - smoothstep(0.174, 0.192, u));
		float cut = stripe(sin((v - 0.5) * 37.7), 0.34) * detail;
		float split = stripe(u - 0.36 - 0.08 * abs(v - 0.5), 0.019);
		float lock = stripe(u - 0.24, 0.024) * stripe(v - 0.5, 0.06);
		float pin = smoothstep(0.25, 0.29, v) * (1.0 - smoothstep(0.71, 0.75, v));
		warm = min(1.0, 0.12 + lip + 0.88 * pin * split + 0.82 * lock);
		gain = (0.61 + fillet * 0.82 + 0.22 * lip) * (1.0 - 0.69 * groove - 0.63 * slot);
		gain *= (1.0 - 0.70 * split) * (1.0 - collar * (0.66 - 0.43 * cut));
		gain *= 0.54 + 0.46 * smoothstep(0.0, 0.13, edge);
		shine = primary.rgb * fillet * gate * (0.39 + 0.37 * pulse);
		shine += neon * (0.63 + 0.87 * pulse) * stripe(v - 0.5, 0.041) * gate;
		shine += CHAMPAGNE * lip * pin * (0.42 + 0.58 * bias) + ICE * lock;
		shine += 0.38 * neon * split * pin + CHAMPAGNE * cut * collar * (0.32 + 0.36 * pulse);
		shine += ICE * stripe(u - 0.201, 0.005) * pin;
	} else if (piece == 2) {
		float a = TAU * u;
		float ticks = stripe(sin(30.0 * a), 0.19) * detail;
		float crest = sq(sq(0.5 + 0.5 * sin(a * 3.0)));
		warm = sector > 0.5 ? 0.89 : 0.0;
		shine = sector < 0.5 ? neon * (0.43 + 0.87 * crest) : CHAMPAGNE * (0.05 + 0.78 * ticks * crest);
		shine *= 0.23 + 0.77 * max(0.0, dot(n, VIEW));
	} else if (piece == 3) {
		roughness = 0.032;
		shine = mix(COBALT, neon, 0.67) * (0.16 + 0.53 * smoothstep(0.0, 0.115, liquid));
		shine += neon * 0.52 * stripe(liquid - 0.053, 0.006);
		gain = 0.95;
	} else {
		float d = min(u, 1.0 - u);
		float slot = stripe(sin(TAU * v), 0.25);
		float cap = 1.0 - smoothstep(0.018, 0.083, d);
		float band = stripe(d - 0.088, 0.009);
		float pattern = stripe(sin(u * PI * 18.0), 0.28) * (1.0 - smoothstep(0.15, 0.32, d));
		warm = min(1.0, cap + band + (outer ? 0.15 : 0.05));
		gain = 0.59 + 0.30 * cap - 0.25 * slot;
		shine = mix(COBALT, neon, pulse) * slot * (0.46 + pulse * 1.15) * gate;
		shine += CHAMPAGNE * (cap * 0.2 + band * 0.72) + neon * pattern * detail * 0.42;
	}
	// Brush marks run with the machined surface and vanish below pixel pitch.
	float brush = sin(531.0 * v + 0.53 * sin(376.0 * v));
	brush *= (1.0 - smoothstep(0.003, 0.009, fwidth(v))) * detail;
	vec3 paint = metal(n, VIEW, world, roughness, warm) * max(0.0, gain) * (1.0 + 0.12 * brush);
	float flash = abs(optics.z) + 0.37 * exp2(-5.0 * wave.w);
	paint += mix(GOLD, FAULT, step(optics.z, -0.001)) * flash * (0.15 + 0.23 * pulse);
	float near_side = smoothstep(-0.22, 0.20, world.z);
	ALBEDO = finish_light((paint + shine * (0.94 + 0.21 * activity.w)) * (0.46 + 0.54 * near_side));
}
