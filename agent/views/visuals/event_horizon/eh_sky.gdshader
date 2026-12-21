// Procedural sky baked once into an equirectangular texture.
// VARIANT 0: the observatory universe — dark, dusty, a warm galactic band crossing
//            behind the black hole so the lensing has structure to bend.
// VARIANT 1: the parallel universe — blue / violet / magenta nebulae, dense silver
//            star fields and a vast spiral vortex.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform int u_variant = 0;
uniform float u_face_res = 1024.0;

vec3 star_color(float t) {
	vec3 c = mix(vec3(1.0, 0.62, 0.38), vec3(1.0, 0.93, 0.84), smoothstep(0.0, 0.45, t));
	return mix(c, vec3(0.70, 0.82, 1.0), smoothstep(0.55, 1.0, t));
}

// One star per cell, evaluated over the 8 nearest cells so big stars never clip.
vec3 star_layer(vec3 d, float scale, float density, float size_min, float size_max, float gain, float tint) {
	vec3 p = d * scale;
	vec3 base = floor(p - 0.5);
	vec3 col = vec3(0.0);
	for (int z = 0; z < 2; z++) {
		for (int y = 0; y < 2; y++) {
			for (int x = 0; x < 2; x++) {
				vec3 c = base + vec3(float(x), float(y), float(z));
				float h = eh_hash13(c + 0.37);
				if (h > density) {
					continue;
				}
				vec3 jitter = eh_hash33(c + 4.1);
				vec3 sp = normalize(c + 0.15 + jitter * 0.7);
				float ang = length(d - sp);
				float rnd = eh_hash13(c + 9.7);
				float mag = pow(rnd, 7.0);
				float size = mix(size_min, size_max, mag);
				float core = exp(-(ang * ang) / (size * size));
				float halo = exp(-ang / (size * 5.0)) * 0.035 * mag;
				vec3 sc = mix(vec3(1.0), star_color(eh_hash13(c + 2.3)), tint);
				col += sc * (core + halo) * (0.18 + mag * 6.0) * gain;
			}
		}
	}
	return col;
}

void fragment() {
	float lon = (UV.x - 0.5) * EH_TAU;
	float lat = UV.y * EH_PI;
	vec3 d = normalize(vec3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon)));
	float px = 2.0 / u_face_res;
	vec3 col = vec3(0.0);

	if (u_variant == 0) {
		// ---------------------------------------------------------------- observatory
		// The galactic band passes almost straight behind the black hole as seen from
		// the observatory camera (looking towards -z), tilted ~28 degrees on screen.
		vec3 back = normalize(vec3(0.0, -0.13, -1.0));
		vec3 along = normalize(vec3(0.88, 0.47, 0.0));
		vec3 n = normalize(cross(back, along));
		float band_lat = dot(d, n);
		float band_lon = dot(d, along);
		float band = exp(-pow(band_lat / 0.20, 2.0));
		float core = exp(-pow(band_lat / 0.075, 2.0));

		vec3 q = d * 3.2;
		float warp = eh_fbm3(q * 0.8, 4);
		float neb = eh_fbm3(q + warp * 1.6, 7);
		float fine = eh_fbm3(d * 22.0 + warp, 5);
		float dust = smoothstep(0.42, 0.68, eh_fbm3(d * 7.0 + vec3(warp * 2.0), 6));

		vec3 glow_a = vec3(0.52, 0.40, 0.31);
		vec3 glow_b = vec3(0.30, 0.33, 0.42);
		vec3 galaxy = mix(glow_b, glow_a, smoothstep(0.2, 0.8, neb)) * band * (0.25 + neb * 0.9);
		galaxy += vec3(0.85, 0.62, 0.42) * core * fine * 0.55 * (0.6 + 0.4 * sin(band_lon * 3.0 + 1.0));
		galaxy *= 1.0 - dust * band * 0.85;
		col += galaxy * 0.04;

		// a few faint, far emission clouds outside the band
		float cloud = smoothstep(0.55, 0.85, eh_fbm3(d * 2.2 + 11.0, 6));
		col += vec3(0.30, 0.10, 0.06) * cloud * 0.012;
		col += vec3(0.06, 0.12, 0.16) * smoothstep(0.6, 0.9, eh_fbm3(d * 2.6 + 41.0, 6)) * 0.018;

		// unresolved star haze only — resolved stars are drawn in the raymarch
		float band_boost = 1.0 + band * 4.0;
		col += star_layer(d, 520.0, 0.05 * band_boost, px * 0.6, px * 0.9, 0.002, 0.6);
	} else {
		// ---------------------------------------------------------------- parallel universe
		vec3 axis = normalize(vec3(0.0, 0.035, -1.0));
		vec3 ref = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
		vec3 ref2 = cross(axis, ref);
		float ca = dot(d, axis);
		float rr = acos(clamp(ca, -1.0, 1.0));
		float th = atan(dot(d, ref2), dot(d, ref));
		float arm = sin(th * 2.0 + log(rr + 0.02) * 4.2);
		float spiral = smoothstep(-0.2, 1.0, arm) * exp(-rr * 1.15) * smoothstep(0.02, 0.25, rr);

		vec3 q = d * 2.4;
		float w1 = eh_fbm3(q * 0.9 + 3.0, 5);
		float w2 = eh_fbm3(q * 1.1 + 17.0, 5);
		vec3 wq = q + vec3(w1, w2, w1 * w2) * 2.2;
		float neb = eh_fbm3(wq, 7);
		float neb2 = eh_fbm3(wq * 1.9 + 5.0, 6);
		float filaments = pow(1.0 - abs(eh_fbm3(d * 9.0 + wq * 0.5, 6) * 2.0 - 1.0), 6.0);

		vec3 deep = vec3(0.012, 0.018, 0.055);
		vec3 blue = vec3(0.10, 0.28, 0.85);
		vec3 violet = vec3(0.45, 0.16, 0.85);
		vec3 magenta = vec3(0.95, 0.20, 0.55);
		vec3 cyan = vec3(0.35, 0.85, 1.0);

		col = deep * (0.6 + 0.4 * neb);
		vec3 cloud_col = mix(blue, violet, smoothstep(0.35, 0.65, neb2));
		cloud_col = mix(cloud_col, magenta, smoothstep(0.62, 0.85, neb) * 0.8);
		float cloud = smoothstep(0.38, 0.85, neb);
		col += cloud_col * cloud * 0.22;
		col += mix(cyan, vec3(1.0), 0.3) * filaments * cloud * 0.10;
		col += mix(violet, cyan, 0.5 + 0.5 * arm) * spiral * (0.25 + neb * 0.6) * 0.55;
		col += vec3(0.75, 0.80, 1.0) * exp(-rr * 9.0) * 0.25;
		float dark = smoothstep(0.5, 0.75, eh_fbm3(d * 5.0 + 23.0, 6));
		col *= 1.0 - dark * 0.55 * cloud;

		col += star_layer(d, 108.0, 0.065 * (0.5 + cloud), px * 0.68, px * 1.18, 0.54, 0.65);
	}

	COLOR = vec4(col, 1.0);
}
