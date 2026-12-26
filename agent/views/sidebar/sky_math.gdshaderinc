// One full turn per landscape cycle, shared by the sidebar materials.
uniform float phase;
uniform bool night;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float star(vec2 p, float radius) {
	p = abs(p) / radius;
	return 1.0 - smoothstep(0.1, 1.0, length(p) + 7.5 * p.x * p.y);
}

// Overlapping, wind-swept layers. Different speeds carry the thin, bright edges ahead
// of the softer haze. Integer harmonics meet again at the end of the sidebar cycle.
float sky_wind(vec2 p) {
	float swell = sin(2.7 * p.x - 11.0 * phase);
	float curl = sin(4.6 * p.x - 19.0 * phase + 0.7 * swell);
	float near = p.y - 0.22 - 0.11 * swell - 0.045 * curl;
	float far = p.y - 0.06 - 0.085 * sin(3.8 * p.x - 12.0 * phase + 0.6);
	float veil = exp(-abs(near) * 9.0) * (0.60 + 0.40 * curl);
	return veil + 0.45 * exp(-abs(far) * 19.0) * (0.55 - 0.45 * swell);
}

// The toolbar and new-session button share a skyline in units of control height.
vec3 sky_gold() {
	return night ? vec3(1.0, 0.83, 0.52) : vec3(0.81, 0.42, 0.12);
}

float sky_stroke(float d, float px) {
	return 1.0 - smoothstep(0.0, px, abs(d));
}

float mountain_profile(float x) {
	float y = 0.095 * sin(2.5 * x - 1.5) + 0.036 * sin(6.7 * x + 1.1);
	return y + 0.017 * sin(14.4 * x) + 0.009 * sin(32.3 * x + 1.3);
}

// Fixed positions keep the stars still while their brightness changes.
float sky_dust(vec2 p, float cycle, float px) {
	vec2 cell = p * 5.0;
	float seed = hash(floor(cell));
	vec2 at = fract(cell) - 0.18 - 0.64 * vec2(seed, hash(floor(cell) + 3.0));
	float twinkle = sin(cycle * floor(21.0 + 24.0 * seed) + seed * TAU);
	return sky_stroke(length(at), 5.8 * px) * smoothstep(0.53, 0.98, seed) * (0.62 + 0.28 * twinkle);
}

// Distance softens the far bank. A narrow band of mist separates overlapping
// silhouettes, with only short stretches of the crest catching the warm light.
vec3 sky_ridge(vec3 sky, vec3 ground, vec3 tint, float d, float depth, float sun, float px) {
	float near_bank = 1.0 - depth;
	float edge = exp(5.0 * min(d, 0.0));
	float pigment = (0.19 + 0.22 * depth) * (0.38 + 0.62 * edge);
	vec3 rock = mix(ground, tint, pigment);
	vec3 mist = mix(tint, vec3(1.0), night ? 0.48 : 0.86);
	rock = mix(rock, mist, depth * (0.12 + 0.35 * (1.0 - edge)));
	float aa = px * (0.74 + 0.68 * depth);
	float fog = exp(-abs(d) * 14.0) * (0.06 + 0.12 * sun) * near_bank;
	sky = mix(sky, mist, fog);
	sky = mix(sky, rock, 1.0 - smoothstep(-aa, aa, d));
	float gilding = smoothstep(0.42, 0.96, sun);
	vec3 rim = mix(tint, sky_gold(), gilding);
	return mix(sky, rim, sky_stroke(d, px) * (0.16 + 0.53 * gilding) * (1.0 - 0.65 * depth));
}

vec3 trail_glint(vec3 sky, vec2 p, float radius) {
	vec3 ink = night ? vec3(1.0, 0.97, 0.84) : sky_gold() * 0.78;
	float glow = exp(-length(p) * 2.6 / radius);
	return mix(mix(sky, sky_gold(), 0.58 * glow), ink, star(p, radius));
}

// The landscape uses radii as units, with positive Y pointing up. Fade the gold
// trails behind the disc so the crescent opens onto an uninterrupted sky.
vec3 sun_or_moon(vec3 sky, vec3 trails, vec2 p, float aa) {
	float r = length(p);
	if (r > 2.0) {
		return trails;
	}
	sky = mix(sky, trails, smoothstep(1.0, 1.42, r));
	float pulse = sin(phase * 33.0);
	float edge = r - 1.0;
	vec3 fill;
	if (night) {
		vec2 offset = vec2(0.43, 0.30);
		edge = max(edge, 0.94 - length(p - offset));
		fill = mix(vec3(0.72, 0.89, 1.0), vec3(1.0, 0.99, 0.90), 0.64 + 0.33 * p.y);
		// Fade the glow past the two tips so it cannot close the crescent.
		float glow = (1.0 - smoothstep(0.15, 0.32, dot(p, offset))) * exp(-abs(edge) * 5.5);
		sky += vec3(0.65, 0.87, 1.0) * (0.28 + 0.08 * pulse) * glow;
		sky += vec3(1.0, 0.94, 0.78) * star(p - vec2(0.50, 0.31), 0.31 + 0.09 * pulse);
	} else {
		fill = mix(vec3(1.0, 0.41, 0.14), vec3(1.0, 0.92, 0.47), 0.52 + 0.46 * p.y);
		// Alternating long and short rays, softened to a pixel at small UI scales.
		if (r > 1.05) {
			float a = atan(p.y, p.x) * 8.0 - phase * 17.0;
			float tip = 1.53 + 0.13 * cos(a) + 0.08 * pulse;
			float ray = 1.0 - smoothstep(0.0, 0.025 + aa, abs(sin(a)) * r / 8.0);
			ray *= smoothstep(1.05, 1.23, r) * (1.0 - smoothstep(tip - 0.14, tip + aa, r));
			sky = mix(sky, vec3(1.0, 0.64, 0.16), ray * 0.90);
		}
	}
	vec3 c = mix(sky, fill, 1.0 - smoothstep(-aa, aa, edge));
	return mix(c, vec3(1.0, 0.99, 0.87), 0.86 * (1.0 - smoothstep(0.0, aa * 1.4, abs(edge))));
}
