
// GALAXY deep space — port of the backdrop pass in `src/shaders/postShaders.ts`
// (`backdropFrag`) plus the `Backdrop.ts` star field, folded into one full-screen pass.
//
// The original draws this on black; here it is additive over the app, so only light is added:
// the faint dust gradient and the far stars, never a gradient that hides the interface.

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"

uniform int octaves = 4;
uniform float uTime = 0.0;
uniform float fade = 1.0;
uniform float uExposure = 1.0;
uniform float uSky = 1.0;
uniform float uStars = 1.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 frame_center = vec2(640.0, 360.0);
uniform float focal = 640.0;

float fbm(vec3 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) {
			break;
		}
		v += amp * snoise(p);
		p = p * 2.03 + vec3(1.7, -3.1, 2.3);
		amp *= 0.5;
	}
	return v * 0.5 + 0.5;
}

// 7000 additive stars in the original; the same population evaluated per pixel from a
// direction-space cell grid so they stay fixed in the world while the camera moves.
vec3 star_field(vec3 dir) {
	vec2 sph = vec2(atan(dir.z, dir.x), asin(clamp(dir.y, -1.0, 1.0)));
	vec2 grid = sph * 34.0;
	vec2 cell = floor(grid);
	vec3 acc = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float r0 = hash21(c);
			float r1 = hash21(c + vec2(17.13, 9.71));
			vec2 offset = vec2(fract(r0 * 13.7), fract(r0 * 7.31));
			vec2 d = grid - (c + offset);
			float size = 0.010 + pow(r1, 5.0) * 0.055;
			float twinkle = 0.65 + 0.35 * sin(uTime * (0.6 + r0 * 2.2) + r0 * 40.0);
			float bright = (0.030 + pow(r1, 3.0) * 0.55) * twinkle;
			vec3 tint = mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.86, 0.62), fract(r0 * 31.7));
			acc += tint * (exp(-dot(d, d) / (size * size)) * bright);
		}
	}
	return acc;
}

void fragment() {
	vec2 q = (UV * resolution - frame_center) / max(focal, 1.0);
	vec3 dir = normalize(cam_forward + cam_right * q.x - cam_up * q.y);

	float n = fbm(dir * 2.1 + vec3(0.0, 0.0, uTime * 0.003));
	float band = exp(-pow(dot(dir, normalize(vec3(0.3, 1.0, 0.2))) * 3.0, 2.0));
	vec3 col = vec3(0.004, 0.007, 0.016) * (0.5 + n);
	col += vec3(0.05, 0.034, 0.018) * band * smoothstep(0.4, 0.95, n);
	float m = fbm(dir * 3.6 + vec3(3.0, 1.0, -2.0));
	col += vec3(0.008, 0.02, 0.05) * smoothstep(0.5, 1.0, m);

	vec3 stars = star_field(dir) * uStars;
	col += stars;
#ifdef GALAXY_INK
	// Light theme: the dust band is dropped — a dark wash over white chat reads as a dirty screen —
	// so all that is left of the sky is the far star field as faint ink specks.
	float ink = clamp(galaxy_ink_level(stars) * 1.8, 0.0, 0.28) * uExposure * fade;
	COLOR = vec4(vec3(0.20, 0.24, 0.38), ink);
#else
	COLOR = vec4(col * uSky * uExposure * fade, 1.0);
#endif
}
