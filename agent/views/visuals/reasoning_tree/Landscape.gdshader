shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

// Same layer order and ink marks as InkLandscape.gd.
const int ROCK = 0;
const int INK = 1;
const int ROOF = 2;
const int GILT = 3;
const int WINDOW = 4;
const int FALL = 5;
const int MIST = 6;
const int LANTERN = 7;
const int CRANE = 8;

varying flat int mark;
varying vec2 point;
varying vec4 ridge;
varying vec4 cycle;
varying vec3 pigment;
varying float weight;

// Cross the open sky above the pavilion twice a year. The primary feathers
// lag the elbow, with different phases for the leader and the two followers.
vec2 migrate(vec2 p, vec4 rig, inout float alpha) {
	float season = mod(year_phase + 0.05, 4.0);
	float u = mod(season, 2.0);
	if (u <= 0.075 || u >= 1.0 || alpha <= 0.0) {
		alpha = 0.0;
		return vec2(0.0);
	}
	// The palette freezes on completion. A flock already aloft keeps moving.
	u = min(1.0, u + max(finish, 0.0) * 0.13);
	float dir = season < 2.0 ? 1.0 : -1.0;
	float t = dir > 0.0 ? u : 1.0 - u;
	float i = rig.z;
	float phase = seconds * (5.7 + 0.27 * i) - 1.62 * i;
	float scale = 1.0 - 0.17 * i;
	float size = mix(1.05, 0.77, t) * scale;
	vec2 center = vec2(-849.0 + 620.0 * t, -501.0 - 313.0 * t - 40.0 * sin(t * PI));
	center += vec2(i == 0.0 ? 0.0 : (-68.0 - 12.0 * i) * dir, i == 0.0 ? 0.0 : (i == 1.0 ? 49.0 : -19.0));
	center.y += 3.0 * sin(phase - 1.37) + 7.0 * sin(seconds * 1.55 + i);
	float wing = rig.y;
	if (wing != 0.0) {
		float arm = min(17.0, -p.y);
		float hand = max(0.0, -p.y - 17.0);
		float elbow = 0.47 + 0.91 * sin(phase) + 0.18 * wing;
		float wrist = 0.06 + 1.24 * sin(phase - 0.61 - 0.014 * hand) + 0.21 * wing;
		p.y = -arm * sin(elbow) - hand * sin(wrist);
		p.x -= 0.62 * wing * (arm * cos(elbow) + hand * cos(wrist));
	}
	p.y -= p.x * (0.11 + 0.057 * cos(phase));
	alpha *= (1.0 - smoothstep(0.78, 1.0, u)) * smoothstep(0.075, 0.183, u) * (0.58 + 0.35 * scale);
	alpha *= smoothstep(-810.0, -736.0, center.y);
	return center + p * vec2(dir, 1.0) * size;
}

void vertex() {
	mark = int(COLOR.r * 255.0 + 0.5);
	pigment = COLOR.gba;
	float depth = COLOR.g;
	point = VERTEX;
	ridge = CUSTOM0;
	cycle = seasons(0.00019 * point.x);
	weight = smoothstep(0.12, 0.90, growth - 0.30 * abs(point.x) / 800.0 - depth * 0.10);
	weight *= 1.0 - smoothstep(0.43, 1.51, finish - depth * 0.22);
	if (mark == CRANE) {
		VERTEX = migrate(VERTEX, ridge, weight);
		point = VERTEX;
		depth = 0.0;
	} else if (mark == MIST) {
		float t = fract(seconds * 0.69 + pigment.y);
		VERTEX += vec2(19.0 * t * cos(8.0 * pigment.y), -27.0 * t);
		weight *= sin(t * PI);
	}
	VERTEX += gaze * vec2(14.0, 4.8) * (1.0 - 0.81 * depth);
}

float dye_grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1129, 0.1351));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float ink_noise(vec2 p) {
	vec2 root = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(dye_grain(root), dye_grain(root + vec2(1, 0)), t.x);
	float b = mix(dye_grain(root + vec2(0, 1)), dye_grain(root + vec2(1, 1)), t.x);
	return mix(a, b, t.y);
}

vec4 mountain(float drop) {
	float depth = ridge.w;
	float h = max(0.0, -point.y);
	float base = clamp(drop / max(26.0, ridge.x), 0.0, 1.0);
	// Broken vertical washes and thin diagonal fissures beneath the ridgeline.
	vec2 p = point + vec2(depth * 253.0, 0.0);
	float vein = ink_noise(p * vec2(0.019, 0.013));
	vec2 fiber = vec2(p.x * 0.16 - p.y * 0.027 + vein * 2.73, p.y * 0.014);
	float grit = ink_noise(fiber);
	float fracture = ink_noise(fiber * vec2(3.1, 3.9) + vec2(0.0, grit));
	float slash = max(0.0, 2.0 * grit - 0.97) * (0.36 + 0.64 * fracture);
	float face = smoothstep(-1.18, 1.38, ridge.z * 0.66 + ridge.y * 0.44 + vein - 0.5);
	float lit = 0.56 * face + 0.32 * slash + 0.28 * vein + 0.09 * fracture;
	float edge = max(0.65, fwidth(drop) * 0.7);
	float rim = 1.0 - smoothstep(0.0, edge + 0.16, abs(drop));
	float mica = (1.0 - smoothstep(0.008, 0.043, abs(grit - 0.50))) * smoothstep(0.54, 0.88, lit);
	float plateau = (1.0 - depth) * 0.31;
	vec3 rock = mix(vec3(0.036, 0.081, 0.15), vec3(0.064, 0.39, 0.405), lit);
	rock += plateau * vec3(0.21, 0.38, 0.48);
	rock = mix(rock, vec3(0.14, 0.073, 0.22) + vec3(0.13, 0.23, 0.23) * lit, cycle.x * 0.69);
	rock = mix(rock, vec3(0.09, 0.074, 0.13) + vec3(0.36, 0.16, 0.07) * lit, cycle.z * 0.84);
	rock = mix(rock, vec3(0.056, 0.12, 0.21) + vec3(0.19, 0.29, 0.42) * lit, cycle.w);
	float snow = (1.0 - smoothstep(1.0, 3.6 + 22.0 * slash, drop)) * cycle.w;
	rock = mix(rock, vec3(0.74, 0.94, 1.0), snow * (0.27 + 0.38 * face));
	float foil = (0.57 * rim + 0.36 * mica) * lit;
	rock = mix(rock, gold(0.86), foil);
	// A slow crosswind leaves a different band of mist on each slope.
	vec2 drift = vec2(p.x * 0.007 + seconds * (0.055 + depth * 0.033), p.y * 0.042);
	float fog = ink_noise(drift + vec2(0.0, 0.41 * sin(0.024 * p.x + seconds * 0.17)));
	float veil = smoothstep(0.08, 0.98, base + 0.74 * (fog - 0.42));
	vec3 air = mix(vec3(0.27, 0.59, 0.65), vec3(0.88, 0.60, 0.39), cycle.z);
	air = mix(air, vec3(0.67, 0.60, 0.82), cycle.x);
	rock = mix(rock, air, veil * (0.31 + 0.26 * fog));
	if (!night) {
		rock = mix(rock, vec3(0.94, 0.97, 1.0), 0.40 * veil + 0.23 * (1.0 - depth));
	}
	if (night) {
		rock *= 1.32 - 0.94 * depth;
	} else {
		rock *= 0.91 - 0.33 * depth;
	}
	float alpha = (0.37 + 0.40 * depth) * (night ? 0.85 : 0.70);
	alpha *= 1.0 - 0.38 * veil;
	alpha *= smoothstep(0.0, 23.0, h) * smoothstep(-edge, edge, drop);
	return vec4(rock, alpha);
}

// The buildings and crooked pines use the same brush. Dark ink sets their
// silhouettes against the mist and warm gold catches the upward edges.
vec4 brush(vec2 uv) {
	float aa = clamp(fwidth(uv.x) * 0.63, 0.54, 1.57);
	float r = ridge.x;
	float cover = 1.0 - smoothstep(max(0.0, r - aa), r + aa, abs(uv.x));
	cover *= min(1.0, r / aa + 0.27);
	float depth = pigment.x;
	vec3 mineral = night ? vec3(0.035, 0.065, 0.092) : vec3(0.068, 0.17, 0.22);
	vec3 ink = mineral + vec3(0.055, 0.11, 0.14) * (1.0 - depth);
	float opacity = mix(0.34, 0.91, depth);
	if (mark == CRANE) {
		vec3 pearl = night ? vec3(1.0, 0.94, 0.80) : vec3(0.50, 0.58, 0.63);
		vec3 jet = night ? vec3(0.13, 0.24, 0.37) : vec3(0.052, 0.12, 0.19);
		ink = mix(jet, pearl, depth);
		ink = mix(ink, gold(0.84), 0.21 * smoothstep(0.44, 0.95, uv.y));
		if (depth < 0.01) {
			ink = ember();
		}
		opacity = ridge.y < 0.0 ? 0.78 : 1.0;
	} else if (mark == INK) {
		ink += vec3(0.067, 0.069, 0.027) * pigment.y;
		if (r < 2.1) {
			ink = mix(ink, vec3(0.62, 0.81, 0.90), 0.46 * cycle.w * smoothstep(0.1, 0.74, pigment.y));
		}
	} else if (mark == GILT) {
		ink = gold(0.64 + 0.17 * pigment.y);
		opacity = 0.74;
	} else if (mark == ROOF) {
		ink = mix(mineral, jade(0.43), 0.48 * (1.0 - smoothstep(-r, r, uv.x)));
		ink = mix(ink, vec3(0.78, 0.94, 1.0), 0.81 * cycle.w * smoothstep(0.25, 0.74, uv.x / r));
		opacity = 1.0;
	} else if (mark == FALL) {
		float t = uv.y;
		float jet = t * 33.0 - seconds * 13.0 + pigment.y * 56.0;
		float spray = 0.5 + 0.5 * sin(1.24 * jet + 0.72 * sin(3.0 * jet));
		ink = night ? vec3(0.68, 0.94, 1.0) : vec3(0.95, 1.0, 1.0);
		ink = mix(ink, gold(0.92), 0.27 * spray + 0.14 * cycle.z);
		opacity = (0.38 + 0.78 * spray) * smoothstep(0.01, 0.24, t) * (1.0 - smoothstep(0.82, 1.0, t));
	} else if (mark == WINDOW) {
		float glow = 0.82 + 0.13 * sin(seconds * 1.75 + 43.1 * pigment.y) + 0.05 * sin(4.7 * seconds);
		ink = gold(glow + 0.08 * sin(uv.y * 4.6));
		opacity = 0.98;
	}
	return vec4(ink, opacity * cover * pigment.z);
}

void fragment() {
	vec4 ink;
	if (mark == ROCK) {
		ink = mountain(UV.y);
	} else if (mark == MIST || mark == LANTERN) {
		float spread = exp2(-dot(UV, UV) * 5.1) * pigment.z;
		if (mark == LANTERN) {
			float warm = 0.86 + 0.14 * sin(seconds * 1.6 + pigment.y * 9.4);
			ink = vec4(gold(0.72), spread * warm);
		} else {
			ink = vec4(0.72, 0.91, 0.98, spread);
		}
	} else {
		ink = brush(UV);
	}
	float fade = 1.0 - smoothstep(690.0, 790.0, abs(point.x));
	COLOR = vec4(ink.rgb, ink.a * weight * fade);
}
