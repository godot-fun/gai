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

// Both skies use radii as units, with positive Y pointing up. Fade the gold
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
