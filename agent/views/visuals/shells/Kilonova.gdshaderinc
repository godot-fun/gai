#include "KilonovaJets.gdshaderinc"
#include "MergerFilaments.gdshaderinc"

// A time-lapse in expanding coordinates. Dense equatorial debris forms
// a pair of tidal fans. Faster material escapes through the poles, where
// the optical depth falls earlier. Each cell emits and absorbs light.
vec4 merger_cell(vec3 position, vec3 offset, float age, float cooling) {
	vec3 p = position;
	float r = length(p);
	float height = abs(p.y);
	float drift = log(1.0 + age);
	p.xz = spin(p.xz, -binary_orbit.z + 1.94 * r - 0.34 * drift);
	// Stretch the turbulence radially. As the debris coasts, smaller
	// folds ride with their parent clumps instead of boiling in place.
	vec3 q = p / (0.26 + 0.71 * r) * 3.97 + offset;
	q += vec3(-0.29, 0.23, 0.18) * drift;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.29 + 1.63 * a) - 0.5;
	float c = cloud_sample(q.yzx * 5.72 + 1.17 * a + 1.93 * b) - 0.5;
	float d = cloud_sample(q * 13.62 + 1.63 * c + 1.33 * b) - 0.5;
	float e = cloud_sample(q.zxy * 37.8 + 1.37 * d + 1.16 * c) - 0.5;
	float f = a + 0.59 * b + 0.29 * c + 0.11 * d + 0.048 * e;
	float drifted = r + 0.22 * f + 0.09 * c + 0.04 * d;
	float density = smoothstep(-0.34, 0.47, f + 0.35 * c);
	float cloud = smoothstep(-0.39, 0.33, -a + 0.56 * d);
	float ridges = bell((b + c * 0.37 - 0.146 + 0.055 * e) * 17.6);
	float grain = 0.34 + 0.81 * density + 0.71 * ridges;
	// The two sides of the spiral have different velocity and thickness.
	float mid = p.y - 0.13 * p.x * p.z - 0.049 * b;
	float plane = length(vec3(p.x * 0.83, mid * 3.21, p.z * 1.27));
	float band = plane - 0.89 - 0.16 * p.x + 0.36 * f + 0.092 * c;
	float fan = bell(band * 3.63);
	float gap = 1.0 - smoothstep(0.28, 0.59, abs(mid));
	float tidal = (0.13 + 0.88 * density) * fan * gap;
	float crest = bell(band * 12.56) + 0.43 * bell((band - 0.21 + 0.087 * d) * 16.1);
	float belt = bell((mid + 0.011 * d) * 12.96) * bell((drifted - 0.68) * 2.27);
	float knots = smoothstep(0.23, 0.71, f + 0.54 * d);
	float line = (crest * (0.33 + 1.06 * knots) * gap + belt * (0.19 + knots));
	vec3 gold = mix(vec3(1.69, 0.48, 0.076), vec3(0.77, 0.035, 0.074), cooling);
	vec3 copper = mix(vec3(0.89, 0.037, 0.132), vec3(0.23, 0.016, 0.097), cooling);
	vec3 rim = mix(vec3(1.66, 1.03, 0.37), vec3(1.31, 0.32, 0.085), cooling);
	vec3 light = mix(copper, gold, 0.13 + 0.81 * density) * grain * (0.88 * tidal + 0.14 * belt);
	light += rim * line * (0.29 + 0.96 * grain);
	// A hollow, scalloped wind on each side of the orbital plane. The
	// rapidly fading blue component leaves the copper-rich waist in view.
	vec2 radial = p.xz + vec2(0.106 * p.y, 0.071 * sin(p.y * 4.7 + a));
	float lobe = length(vec3(radial * vec2(1.67, 2.02), (height - 0.46) * 1.44));
	float surface = lobe - 0.84 + 0.39 * f + 0.16 * c - 0.17 * p.y;
	float lobes = bell(surface * 3.27) * smoothstep(0.039, 0.39, height);
	float front = bell(surface * 12.3) + 0.47 * bell((surface + 0.197 + 0.13 * b) * 14.2);
	float violet = smoothstep(-0.26, 0.43, b + 0.42 * c - 0.19 * p.y);
	vec3 blue = mix(vec3(0.022, 0.61, 1.43), vec3(0.39, 0.054, 1.09), violet);
	vec3 ice = mix(vec3(0.085, 0.88, 1.38), vec3(0.66, 0.31, 1.19), violet);
	float decay = 1.0 - 0.79 * smoothstep(4.0, 17.0, age);
	vec3 aurora = blue * (0.16 + 0.67 * density) * grain + ice * front * (0.063 + 0.88 * knots);
	light += aurora * lobes * decay;
	float core = exp(-drifted * drifted * 12.3) * (0.44 + 0.83 * grain) * (1.0 - 0.91 * cooling);
	light += mix(vec3(0.22, 0.65, 1.29), vec3(0.93, 0.23, 0.091), cooling) * core;
	float soot = cloud * (0.94 * fan + belt * 1.52) * (0.26 + 0.74 * cooling);
	float opacity = tidal * 0.77 + 0.34 * line + 1.43 * soot + 0.58 * lobes * (0.26 + density) + core * 0.47;
	return vec4(light * (0.12 + 0.46 * density * density), opacity * 0.62);
}

vec4 kilonova_volume(vec3 eye, vec3 ray, float jitter) {
	float age = binary_orbit.x;
	float strength = smoothstep(0.0, 0.39, age) * remnant_visibility();
	vec3 camera = eye / (stellar_radii.x * ejecta_extent());
	vec3 offset = vec3(seed_offset(), 0.074 * seed);
	vec3 jets = merger_jets(camera, ray, age, jitter);
	vec3 shockwave = prompt_shock(eye / stellar_radii.x, ray, age, offset);
	shockwave += breakout_rays(eye / stellar_radii.x, ray, age, offset);
	float centre = -dot(camera, ray);
	vec3 tangent = camera + ray * centre;
	float chord = 2.62 - dot(tangent, tangent);
	if (chord <= 0.0 || strength <= 0.0) {
		return vec4(jets + shockwave, 1.0);
	}
	float span = sqrt(chord);
	float front = max(centre - span, 0.0);
	float ds = (centre + span - front) / 40.0;
	float cooling = smoothstep(2.67, 19.0, age);
	float expansion = 1.0 - 0.46 * smoothstep(6.0, 21.0, age);
	float clear = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < 40; i++) {
		float depth = front + (float(i) + 0.5 + 0.35 * jitter) * ds;
		vec3 point = camera + depth * ray;
		vec4 gas = merger_cell(point, offset, age, cooling);
		float step_length = strength * expansion * ds * 3.96;
		float attenuation = exp(-gas.a * step_length);
		light += gas.rgb * step_length * clear * (0.5 + 0.5 * attenuation);
		clear *= attenuation;
		if (clear < 0.015) {
			break;
		}
	}
	vec4 fans = equatorial_fans(camera, ray, offset, age);
	vec3 bubbles = polar_bubbles(camera, ray, offset, age);
	light = (light + 0.72 * bubbles) * fans.a + 0.52 * fans.rgb;
	clear *= fans.a;
	light += jets * (0.34 + 0.66 * clear) + shockwave;
	return vec4(light, clear);
}
