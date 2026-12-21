shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/stellar_field/sf_common.gdshaderinc"
#include "res://agent/views/visuals/stellar_field/sf_gas.gdshaderinc"

uniform int steps = 48;
uniform vec4 amounts;
uniform vec2 resolution;
uniform vec3 cam_pos;
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_forward;
uniform vec2 center;
uniform float focal;
uniform float time;
uniform float seed;
uniform float spin;
uniform float blast_age;

// RGB stores blue, violet and amber emission. Alpha is extinction per world unit.
// On the unwrapped arm, high-opacity cold dust cuts through luminous pockets of gas.
vec4 sf_disk_gas(vec3 p) {
	float r = length(p.xz);
	if (r > 1.56) {
		return vec4(0.0);
	}
	vec2 arm = sf_rotate(p.xz, -sf_arm_angle(r));
	vec3 q = vec3(arm.x * 11.8, p.y * 12.0, arm.y * 15.2) + vec3(seed, 7.7, -6.8);
	vec3 n = sf_turbulence(q + sf_cloud_noise(p * 5.9) * 1.15);
	float height = p.y / (0.022 + 0.070 * r) + 1.73 * (n.x - 0.5);
	float side = arm.y / (r + 0.08) * sign(arm.x) + 0.74 * (n.x - 0.5) + 0.15 * (n.y - 0.5);
	float density = sf_gauss(side * 2.27) + 0.61 * sf_gauss((side + 0.58) * 4.13);
	float edge = 1.0 - smoothstep(0.76, 1.48, r + n.y * 0.10);
	float knots = smoothstep(0.44, 0.74, n.x * 0.61 + n.y * 0.24 + n.z * 0.15);
	float layer = sf_gauss(height) * (0.11 + density);
	float base = edge * smoothstep(0.056, 0.26, r);
	float gas = layer * (0.96 + 7.83 * knots);
	float lane = sf_gauss((side - 0.22) * 8.8) + 0.36 * sf_gauss((side + 0.31) * 16.0);
	float clouds = smoothstep(0.29, 0.74, n.x * 0.63 + n.y * 0.37);
	float dust = sf_gauss(height - 0.62) * (36.5 * lane + 1.75 * density) * clouds;
	float depth = (gas + dust) * base;
	vec3 tint = mix(vec3(0.05, 0.39, 0.055), vec3(0.78, 0.17, 0.06), smoothstep(0.24, 0.67, n.y));
	float hydrogen = smoothstep(0.59, 0.77, n.x + 0.22 * (n.z - 0.5));
	tint = mix(tint, vec3(0.014, 0.54, 0.83), hydrogen);
	tint = mix(vec3(0.13, 0.08, 0.77), tint, smoothstep(0.20, 0.51, r));
	return vec4(tint * (0.062 + 0.50 * knots) * gas / max(gas + dust, 0.001), depth);
}

// A stellar wind inflates two open cavities. The lit skin, secondary folds and
// denser foreground dust have different depths and different emission spectra.
vec4 sf_wind_gas(vec3 p) {
	float t = p.y / 0.76;
	float lobe = abs(t);
	vec2 local = p.xz - vec2(0.17 * sin(t * 3.7), 0.0);
	float r = length(local);
	if (lobe > 1.33 || r > 0.98) {
		return vec4(0.0);
	}
	vec2 dir = local / max(r, 0.001);
	float shell = sf_lobe_radius(dir, clamp(t, -1.19, 1.19), seed, time);
	vec3 q = vec3(dir * (2.53 + r * 1.42), t * 2.63) + vec3(seed, -7.72, seed);
	q.z += r * 1.94 - sign(t) * time * 0.048;
	q.xy += local * 2.61;
	vec3 n = sf_turbulence(q);
	float front = r / shell - 1.0 + (n.x - 0.5) * 0.69;
	float edge = 1.0 - smoothstep(0.86, 1.24, lobe + 0.47 * (n.x - 0.5) + 0.12 * (n.y - 0.5));
	float cooling = smoothstep(0.20, 0.79, lobe + 0.58 * (n.x - 0.5));
	float skin = sf_gauss(front * 23.0) + 0.57 * sf_gauss((front + 0.19 + 0.11 * n.y) * 24.0);
	float smoke = sf_gauss((front + 0.06) * 3.6);
	float flare = sf_cloud_noise(vec3(dir * 19.0, t * 4.7) + n.x * 2.67);
	float holes = smoothstep(0.32, 0.74, 0.58 * n.x + 0.42 * flare);
	float rim = sf_gauss((lobe - 0.93 + 0.37 * (n.x - 0.5)) * 13.0) * smoke;
	float filaments = (skin * 1.12 + 0.95 * rim) * (0.18 + 0.82 * holes);
	float dust = smoothstep(0.45, 0.76, n.x) * sf_gauss((front - 0.09) * 6.3);
	float depth = (0.25 * smoke + 3.56 * filaments + 17.8 * dust) * edge;
	vec3 tint = mix(vec3(0.84, 0.09, 0.024), vec3(0.12, 0.33, 0.06), smoothstep(0.17, 0.50, lobe));
	tint = mix(tint, vec3(0.008, 0.055, 0.97), cooling);
	tint += vec3(0.32, 0.25, 0.0) * sf_gauss((front + 0.19) * 9.4);
	float emission = 0.018 + 0.75 * filaments + 0.026 * n.y + 0.078 * n.z;
	return vec4(tint * emission * (1.0 - 0.98 * dust) * (0.57 + 0.63 * flare), depth);
}

// A hollow remnant with denser, hotter material on its corrugated leading edge.
vec4 sf_ejecta_gas(vec3 p, float radius) {
	float r = length(p);
	vec3 dir = p / max(0.0001, r);
	vec3 q = dir * 3.42 + vec3(seed, 3.23, r / radius * 1.82);
	vec3 n = sf_turbulence(q);
	float fold = (n.x - 0.5) * 0.84 + (n.y - 0.5) * 0.076 + 0.094 * sin(dir.x * 8.0 + dir.z * 4.1);
	float d = r / radius - 0.86 + fold;
	float rim = sf_gauss(d * 34.0) + 0.81 * sf_gauss((d + 0.17 + 0.067 * n.z) * 37.0);
	float gas = sf_gauss((d + 0.12) * 5.68);
	float ridges = sf_gauss((n.x + 0.07 * n.z - 0.51) * 36.0);
	float material = smoothstep(0.36, 0.77, n.y * 0.71 + n.z * 0.29);
	float depth = (0.19 * gas + 3.73 * rim + ridges * gas * 2.7) * (0.08 + material) / radius;
	vec3 tint = mix(vec3(0.68, 0.13, 0.02), vec3(0.065, 0.06, 1.0), smoothstep(-0.20, 0.07, d + (n.x - 0.5) * 0.95));
	return vec4(tint * (0.08 + 0.34 * material + 0.39 * ridges), depth);
}

vec4 sf_trace(vec3 origin, vec3 ray, float offset, bool shell) {
	bool disk = amounts.x > amounts.y && !shell;
	float radius = 1.0;
	if (shell) {
		float explosion = (0.12 + 1.69 * (1.0 - exp(-blast_age * 2.0))) * (1.0 - sf_gather(blast_age));
		radius = max(0.03, amounts.z > 0.001 ? explosion : (1.0 - exp(-time * 3.8)) * 1.15);
	}
	float bound = shell ? radius * 1.32 : (disk ? 1.60 : 1.24);
	float closest = -dot(origin, ray);
	vec3 foot = origin + ray * closest;
	float chord = bound * bound - dot(foot, foot);
	if (chord <= 0.0) {
		return vec4(0.0);
	}
	float span = sqrt(chord);
	vec2 interval = vec2(max(0.0, closest - span), closest + span);
	if (disk && abs(ray.y) > 0.0001) {
		float mid = -origin.y / ray.y;
		float half_height = 0.208 / abs(ray.y);
		interval = vec2(max(mid - half_height, interval.x), min(mid + half_height, interval.y));
	}
	if (interval.y <= interval.x) {
		return vec4(0.0);
	}

	float stride = (interval.y - interval.x) / float(steps);
	vec3 point = origin + ray * (interval.x + stride * offset);
	float throughput = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		vec4 gas;
		if (shell) {
			gas = sf_ejecta_gas(point, radius);
		} else if (disk) {
			gas = sf_disk_gas(point);
		} else {
			gas = sf_wind_gas(point);
		}
		float absorbed = 1.0 - exp(-gas.a * stride);
		light += throughput * absorbed * gas.rgb;
		throughput *= 1.0 - absorbed;
		point += ray * stride;
	}
	float weight = shell ? amounts.z * 0.81 + amounts.w * 0.38 : (disk ? amounts.x : amounts.y);
	return vec4(light, 1.0 - throughput) * weight;
}

void fragment() {
	vec2 px = UV * resolution - center;
	vec3 ray = normalize(cam_forward + (px.x * cam_right - px.y * cam_up) / focal);
	// Neighbouring pixels sample different depths without moving the noise over time.
	float jitter = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	vec3 eye = sf_rot_y(cam_pos, -spin);
	vec3 view = sf_rot_y(ray, -spin);
	vec4 gas = vec4(0.0);
	if (amounts.x + amounts.y > 0.003) {
		gas = sf_trace(eye, view, jitter, false);
	}
	if (amounts.z + amounts.w > 0.003) {
		gas += sf_trace(eye, view, jitter, true);
	}
	// Square-root storage keeps the dim outer wisps intact in an 8-bit viewport.
	COLOR = vec4(sqrt(gas.rgb), gas.a);
}
