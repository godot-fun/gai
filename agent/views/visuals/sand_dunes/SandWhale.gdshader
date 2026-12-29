shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float phase = 0.0;
varying vec3 skin_normal;
varying vec3 local_pos;
varying flat int section;

#include "res://agent/views/visuals/sand_dunes/WhaleMotion.gdshaderinc"

void vertex() {
	int id = INSTANCE_ID;
	section = id;
	float t = phase + 0.5;
	local_pos = anatomy(UV, id, t);
	VERTEX = swim(local_pos, id, t);
	vec2 uv = clamp(UV, vec2(0.002, 0.0), vec2(0.998, 1.0));
	vec2 e = vec2(0.001, 0.0);
	vec3 tangent = posed(uv + e, id, t) - posed(uv - e, id, t);
	vec3 across = posed(uv + e.yx, id, t) - posed(uv - e.yx, id, t);
	skin_normal = normalize(cross(tangent, across));
}

float hash2(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}
float noise2(vec2 p) {
	vec2 f = fract(p);
	vec2 i = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1)), f.x),
	           f.y);
}

float nebula(vec2 p) {
	float v = 0.0;
	float w = 0.53;
	for (int i = 0; i < 5; i++) {
		v += w * noise2(p);
		p = mat2(vec2(1.64, 1.43), vec2(-1.43, 1.64)) * p + 18.5;
		w *= 0.49;
	}
	return v;
}

float stars(vec2 p, float threshold) {
	vec2 cell = floor(p);
	float seed = hash2(cell);
	vec2 offset = fract(p) - 0.5 + 0.48 * (vec2(seed, hash2(cell + 19.53)) - 0.5);
	float intensity = smoothstep(threshold, 1.0, seed);
	return intensity * exp(-dot(offset, offset) * 65.0) * (0.68 + 0.32 * sin(phase * 1.86 + seed * 264.0));
}

void fragment() {
	vec3 n = normalize(skin_normal);
	if (n.z < 0.0) {
		n = -n;
	}
	float light = clamp(dot(n, normalize(vec3(0.92, 0.25, 0.08))), 0.0, 1.0);
	float rim = pow(1.0 - n.z, 2.6);
	float u = UV.x;
	float a = (UV.y - 0.5) * TAU;
	float latitude = asin(sin(a));
	vec2 q = vec2(u * 6.2, latitude * 0.75);
	if (section != 0) {
		q = vec2(u * 2.3, cos(a) * 0.53);
		if (section == 1 || section == 2) {
			vec2 shoulder = vec2((0.96 - local_pos.x) * 3.333, (local_pos.y + 0.043) * 4.1);
			q = mix(shoulder, q, smoothstep(0.056, 0.43, u));
		}
	}
	float cloud = nebula(q * 1.66 + vec2(-phase * 0.041, 2.44));
	float swirl = nebula(q * vec2(1.91, 3.26) + 2.86 * cloud);
	float stream = sin(1.88 * q.x + 0.7 * swirl + 0.47 * phase);
	float belt = exp(-pow(abs(q.y - 0.23 * stream + 0.44 - 0.84 * cloud), 2.0) * 7.0);
	vec3 indigo = vec3(0.024, 0.052, 0.121);
	vec3 blue = vec3(0.052, 0.472, 0.61);
	vec3 pearl = vec3(0.57, 0.95, 1.05);
	vec3 gold = vec3(1.23, 0.672, 0.212);
	float texture_light = smoothstep(0.29, 0.78, cloud);
	vec3 col = mix(indigo, blue, texture_light * (0.31 + 0.54 * belt) * (0.73 + 0.43 * n.y));
	col += pearl * belt * smoothstep(0.49, 0.86, swirl) * 0.63;
	col += gold * (0.17 + 0.39 * cloud) * pow(light, 3.0);
	float glitter = stars(q * 47.0, 0.86) + 0.78 * stars(q * 83.0, 0.75);
	col += mix(pearl, gold, 0.43 + 0.41 * stream) * glitter * (0.58 + 1.18 * belt);
	float grit = noise2(q * 169.0);
	col *= 0.72 + 0.51 * grit;
	if (section == 0) {
		// The grooves of the throat fan out under the jaw.
		float mouth = latitude + 0.096 + 0.29 * smoothstep(0.01, 0.245, u);
		float lane = mouth + 0.42 * smoothstep(0.25, 0.73, u);
		float rib = 0.5 + 0.5 * cos(lane * (39.0 - 5.0 * u) + 0.8 * swirl);
		float belly = smoothstep(0.0, 0.195, -mouth) * (1.0 - smoothstep(0.31, 0.68, u));
		col =
		    mix(col, col * 0.53 + vec3(0.227, 0.286, 0.365) + gold * (0.18 + 0.54 * pow(rib, 5.0)) * swirl, belly);
		col *= 1.0 - 0.93 * exp(-1880.0 * mouth * mouth) * (1.0 - smoothstep(0.18, 0.26, u));
		float eye = length(vec2((u - 0.226) * 1.89, (latitude + 0.206) * 0.19));
		col *= 1.0 - 0.97 * exp(-eye * eye * 1370.0);
		col += gold * (1.46 * exp(-pow(abs(eye - 0.0106) * 380.0, 2.0)) + 0.34 * exp(-eye * 27.0));
		col *= smoothstep(0.003, 0.010, eye);
		col += pearl * exp(-pow(length(vec2((u - 0.224) * 1.89, (latitude + 0.18) * 0.19)) * 351.0, 2.0));
	} else {
		float veins = pow(abs(sin(q.y * 32.0 + 3.1 * cloud + 3.8 * u)), 8.0);
		col += gold * (0.12 + 0.6 * veins) * pow(u, 1.61);
	}
	// Bright seams fragment into grains on the trailing edges.
	float filament = 0.18 * sin(5.28 * q.x + cloud) + 0.47 * cloud + 0.27 * swirl + q.y;
	float tracery = pow(abs(sin(filament * 26.0 + 0.93 * swirl)), 10.0);
	float broken = smoothstep(0.50, 0.815, swirl + 0.121 * grit);
	float flow = (0.28 + 0.8 * grit) * (0.54 + 0.62 * texture_light);
	col += gold * broken * tracery * 0.68 * flow;
	col += pearl * 0.14 * pow(texture_light, 3.0);
	col += rim * mix(pearl, gold, smoothstep(-0.4, 0.57, n.x - 0.27 * n.y)) * (0.83 + 0.93 * grit);
	ALBEDO = col;
}
