shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "nocturne.gdshaderinc"
#include "whale_pose.gdshaderinc"

// All dimensions are in body lengths. +x points to the rostrum, +y up,
// +z towards the audience. The five patches share the same spine motion.
uniform vec2 projection; // screen-space centre and length
varying flat int patch_id;
varying vec3 surface_n;
varying float impulse;

vec3 trunk(float u, vec2 circle) {
	// The nose rounds out quickly. The throat descends below the short
	// upper jaw, stays broad under the flippers, then narrows to the tail.
	float nose = sqrt(max(0.0, 1.0 - pow(1.0 - u, 8.0)));
	float taper = 1.0 - 0.85 * smoothstep(0.22, 1.01, u);
	float radius = nose * taper * (1.0 - 0.62 * smoothstep(0.92, 1.0, u));
	float brow = 0.048 + 0.035 * smoothstep(0.07, 0.36, u);
	float throat = 0.120 + 0.016 * bell((u - 0.28) * 6.8);
	float y = 0.5 * radius * ((brow + throat) * circle.y + brow - throat);
	y += 0.019 * bell(u * 6.4) + 0.012 * bell((u - 0.66) * 7.0);
	// A swept dorsal fin grows from the ridge, with a rounded hump before it.
	float dorsal = pow(max(circle.y, 0.0), 74.0);
	float tip = smoothstep(0.589, 0.703, u) * (1.0 - smoothstep(0.703, 0.736, u));
	y += dorsal * (0.039 * tip + 0.009 * bell((u - 0.651) * 14.0));
	float x = 0.49 - 0.825 * u - 0.021 * tip * tip * dorsal;
	float z = (0.088 + 0.015 * bell((u - 0.20) * 5.0)) * radius * circle.x;
	return vec3(x, y, z);
}

vec3 pectoral(float u, vec2 circle, float side, float beat) {
	// Long tapered flippers with knuckles on the leading edge. Bank the
	// far flipper forward so it clears the near one as the whale rolls.
	float near_fin = 0.5 + 0.5 * side;
	float stroke = sin(beat + 0.64 * side - 1.7 * u);
	float tip = sin(PI * u);
	float chord = 0.036 * sqrt(max(0.0, 1.0 - u * u)) * (0.85 + 0.28 * sin(5.1 * u));
	chord += (0.0015 + 0.0015 * sin(66.0 * u)) * max(0.0, circle.y) * tip;
	float x = 0.209 - (0.093 + 0.142 * near_fin) * u + 0.036 * sin(3.36 * u) + 0.044 * stroke * u;
	float y = -0.045 - u * (0.151 + 0.112 * near_fin + 0.040 * stroke) - 0.038 * tip;
	float z = side * (0.047 + 0.173 * u + 0.053 * sin(PI * u) - 0.046 * u * stroke);
	x += circle.y * chord * (0.48 + 0.52 * smoothstep(0.0, 0.24, u));
	y -= circle.y * chord * (0.4 + 0.40 * u);
	z += circle.x * chord * 0.38;
	return vec3(x, y, z);
}

vec3 shape(int id, vec2 uv, float beat) {
	float u = clamp(uv.x, 0.0, 1.0);
	float a = TAU * (uv.y - 0.5);
	vec2 c = vec2(cos(a), sin(a));
	float side = (id == 1 || id == 3) ? 1.0 : -1.0;
	vec3 p;
	if (id == 0) {
		p = trunk(u, c);
	} else if (id <= 2) {
		p = pectoral(u, c, side, beat);
	} else {
		p = fluke(u, c, side, beat);
	}
	return swim(p, beat);
}

void vertex() {
	patch_id = INSTANCE_ID;
	float beat = stroke_at(motion);
	vec3 p = shape(INSTANCE_ID, UV, beat);
	vec2 h = vec2(0.0015, 0.0);
	vec3 du = shape(INSTANCE_ID, UV + h, beat) - shape(INSTANCE_ID, UV - h, beat);
	vec2 ring = vec2(clamp(UV.x, 0.001, 0.999), UV.y);
	vec3 dv = shape(INSTANCE_ID, ring + h.yx, beat) - shape(INSTANCE_ID, ring - h.yx, beat);
	surface_n = normalize(cross(du, dv));
	float pitch_u = projection.x + p.x * projection.y;
	impulse = resonance(pitch_u, 0.085);
	VERTEX = p;
}

// Hairline metallic seams and pinpoints of light, anchored to the skin.
float foil(float d, float width) {
	float aa = max(0.00001, fwidth(d));
	return bell(d / (width + 0.54 * aa)) * min(1.0, 1.55 * width / aa);
}

float specks(vec2 st, float density) {
	vec2 q = st * density;
	vec2 id = floor(q);
	vec3 seed = fract(id.xyx * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yxz + 33.33);
	seed = fract((seed.xxy + seed.yxx) * seed.zyx);
	vec2 p = fract(q) - 0.16 - seed.xy * 0.68;
	float d = dot(p, p);
	float flash = pow(0.5 + 0.5 * sin(3.25 * clock + seed.x * 93.0), 3.0);
	float gate = smoothstep(0.54, 0.99, seed.z) * (1.0 - smoothstep(0.40, 1.1, length(fwidth(q))));
	return gate * (exp2(-d * 158.0) * (1.3 + flash) + 0.26 * exp2(-d * 25.0));
}

void fragment() {
	vec3 n = normalize(surface_n);
	if (n.z < 0.0) {
		n = -n;
	}
	float u = UV.x;
	float a = (UV.y - 0.5) * TAU;
	float v = sin(a);
	float rim = pow(1.0 - abs(n.z), 2.25);
	float top = max(0.0, dot(n, normalize(vec3(0.43, 0.85, 0.28))));
	float under = max(0.0, dot(n, normalize(vec3(-0.38, -0.93, 0.04))));
	float glitter = specks(vec2(u, a * 0.099), 94.0) + 0.65 * specks(vec2(u, a * 0.116), 157.0);
	float field = marble(vec2(u * 18.0, v * 3.6));
	float salt = noise_at(vec2(u * 438.0, a * 51.0));
	float rock = marble(vec2(u * 68.0, v * 9.0) + field * 3.0);
	float cloud = smoothstep(0.32, 0.88, field * 0.68 + rock * 0.32);
	float sweep = bell((fract(0.72 * u - clock * 0.17 + 0.11 * v) - 0.50) * 11.0);
	float peak = max(impulse, resolve);
	vec3 blue = mix(vec3(0.13, 0.64, 1.0), lagoon, 0.31);
	vec3 violet = vec3(0.34, 0.27, 0.81);
	vec3 gold = mix(vec3(1.0, 0.71, 0.32), amber, 0.22);
	vec3 ice = vec3(0.67, 0.98, 1.0);
	vec3 dark = vec3(0.011, 0.037, 0.108);
	vec3 sea = mix(violet, blue, smoothstep(-0.98, 0.54, n.y + field * 0.61 - 0.40));
	vec3 color = dark + sea * (0.085 + 0.52 * top * top + cloud * 0.34 + 0.044 * salt + 0.21 * sweep);
	color += (0.14 * under + 0.28 * rim) * blue;
	float inlay = 0.0;
	float lines = 0.0;
	float pearl = 0.0;
	if (patch_id == 0) {
		float mask = 1.0 - smoothstep(0.48, 0.68, u);
		float jaw = 0.042 + 0.104 * sin(11.8 * u) - 0.197 * smoothstep(0.114, 0.253, u);
		float lip = v - jaw;
		float face = 1.0 - smoothstep(0.207, 0.257, u);
		// The grooves of the ventral pouch run from the chin past the
		// pectorals. Narrow the spacing towards the tail like harp strings.
		float belly = v - jaw + smoothstep(0.19, 0.51, u) * 0.41;
		float throat = (1.0 - smoothstep(-0.20, 0.08, belly)) * mask;
		float pleat = (v + 0.085 * sin(u * 12.0) - 0.13 * cos(u * 6.0)) * (8.3 + 4.8 * u);
		pleat -= 2.32 * sin(u * 7.28 + 0.26);
		float furrow = abs(fract(pleat) - 0.5);
		float folded = 0.5 + 0.5 * cos(TAU * pleat);
		vec3 ivory = mix(vec3(0.15, 0.36, 0.57), ice, 0.22 + 0.46 * under + 0.14 * rock);
		ivory *= 0.49 + 0.24 * folded + 0.10 * cloud;
		color = mix(color, ivory, throat);
		lines += throat * bell(furrow * 11.0) * 0.54;
		inlay += foil(lip, 0.009) * face + 0.35 * foil(lip + 0.058, 0.009) * face;
		color *= 1.0 - 0.83 * bell((lip + 0.037) * 23.0) * face;
		// Small, irregular tubercles on the rostrum.
		float studs = (u * 44.0 + 0.15 * sin(u * 64.0));
		float crown = v - 0.53 - 0.092 * sin(u * 29.0);
		pearl += face * bell(crown * 18.0) * bell((fract(studs) - 0.5) * 8.4);

		// A second, finer score travels down the flank. Its engraved
		// arcs join at the eye and split around the dorsal fin.
		float spread = smoothstep(0.212, 0.358, u);
		float song = -0.219 + spread * (0.454 + 0.217 * sin(u * 13.22 - 0.65) + 0.072 * sin(25.5 * u));
		float space = 0.061 + 0.126 * spread * (0.52 + 0.46 * cos(u * 14.26));
		float scale_y = (v - song) / space;
		float band = clamp(floor(scale_y + 0.5), -2.0, 2.0);
		float song_mask = smoothstep(0.24, 0.34, u) * (1.0 - smoothstep(0.77, 1.01, u));
		float wire = foil(v - song - space * band, 0.0065 + 0.003 * sweep);
		float trim = 0.5 + 0.5 * sin(4.9 * band - 29.8 * u + 0.87 * motion);
		inlay += wire * song_mask * (0.25 + trim * 0.49);
		inlay += foil(v - song - 0.35 * sin(23.5 * u - 0.8), 0.012) * song_mask;
		pearl += song_mask * bell(fract(9.0 * u - 0.26) * 6.0 - 3.0) * bell((v - song) * 29.0);
		color += blue * 0.12 * song_mask * bell((v - song) * 4.2);
		// Eye, orbit and a single reflection in the cornea.
		vec2 eye = vec2((u - 0.237) * 7.94, v + 0.238);
		float orbit = length(eye * vec2(0.81, 1.08));
		color *= 1.0 - bell(orbit * 9.7);
		inlay += foil(orbit - 0.042, 0.009) + 0.43 * foil(orbit - 0.083, 0.005);
		pearl += 2.0 * bell(length(eye - vec2(-0.013, 0.014)) * 62.0);
		glitter *= 1.0 - 0.98 * max(throat, bell(orbit * 4.4));
	} else {
		float fin = patch_id <= 2 ? 1.0 : 0.0;
		float vane = v * (5.7 - 2.3 * u) + 0.85 * sin(u * 5.0 + v * 1.63);
		float vein = bell((fract(vane) - 0.5) * 8.1);
		float edge = smoothstep(0.44, 0.99, abs(v) + 0.27 * (rock - 0.50));
		color = mix(color, ice * (0.51 + 0.24 * cloud + 0.21 * top), edge * 0.68 + u * 0.28);
		lines += 0.36 * vein * smoothstep(0.02, 0.48, u);
		inlay = foil(abs(v) - 0.83, 0.020) + foil(v - 0.13 * sin(u * 5.0), 0.016);
		pearl += edge * smoothstep(0.57, 0.88, rock) + fin * 0.18 * vein;
		// Let the insertion of the flipper merge into the flank.
		float root = smoothstep(0.065, 0.40, u);
		float joint = mix(smoothstep(0.0, 0.36, u), root, fin);
		color = mix(vec3(0.032, 0.145, 0.254) + blue * (0.21 * top + 0.12 * cloud), color, joint);
		rim *= mix(0.11, 1.0, joint);
		inlay *= joint;
		lines *= joint;
		pearl *= joint;
		if (patch_id == 2) {
			color *= 0.51;
			inlay *= 0.48;
			rim *= 0.62;
		}
	}
	if (patch_id != 0) {
		top *= smoothstep(0.07, 0.30, u);
	}
	float frost = smoothstep(0.48, 0.92, top) * (0.38 + cloud) * (0.31 + 0.69 * rock);
	color += (0.61 * rim + 0.39 * frost + 0.31 * impulse * (0.36 + cloud)) * ice;
	color += mix(ice, gold, 0.33) * (lines + pearl + glitter * (0.64 + 0.93 * peak));
	color += gold * (inlay * (0.95 + peak + 0.71 * sweep) + 0.19 * rim + 0.51 * rim * top);
	if (daylight) {
		// Mineral violet underpainting and a warm, desaturated paper rim.
		float value = dot(color, vec3(0.24, 0.58, 0.18));
		vec3 iris = mix(vec3(0.12, 0.11, 0.32), vec3(0.43, 0.53, 0.83), smoothstep(0.04, 0.54, value));
		iris = mix(iris, vec3(0.98, 0.88, 0.77), smoothstep(0.49, 1.0, value));
		color = mix(color * vec3(0.88, 0.86, 0.96), iris, 0.61);
		vec3 copper = mix(vec3(0.61, 0.28, 0.063), vec3(1.0, 0.83, 0.48), min(1.0, top + 0.61 * sweep + peak));
		color = mix(color, copper, min(0.75, inlay * 0.82));
		color *= 1.0 - 0.40 * smoothstep(0.39, 0.96, rim);
	}
	color = mix(color, finale + color * 0.63, 0.55 * smoothstep(0.0, 0.67, resolve));
	ALBEDO = color;
}
