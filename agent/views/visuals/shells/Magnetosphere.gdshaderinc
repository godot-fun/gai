#include "PulsarFrame.gdshaderinc"

uniform float angular_exposure = 0.0;

// Each loop is the intersection of a ray with a magnetic meridian.
// In that plane a dipole line is r = L sin²(theta). Resolve its fine
// companions analytically, clipping their far sides against the crust.
vec3 magnetic_loops(vec3 eye, vec3 ray, float impact, float limit, float footprint) {
	if (impact > 5.6 || footprint > 0.27) {
		return vec3(0.0);
	}
	float age = pulsar_path.x;
	vec3 x_axis = normalize(cross(magnetic_axis, vec3(0.0, 1.0, 0.0)));
	vec3 y_axis = cross(magnetic_axis, x_axis);
	vec3 light = vec3(0.0);
	for (int i = 0; i < DIPOLE_ARCS; i++) {
		float index = float(i);
		vec3 arc = dipole_arc(index);
		vec3 direction = cos(arc.z) * x_axis + sin(arc.z) * y_axis;
		vec3 normal = cross(magnetic_axis, direction);
		float denom = dot(normal, ray);
		if (abs(denom) < 0.025) {
			continue;
		}
		float depth = -dot(eye, normal) / denom;
		if (depth <= 0.0 || depth >= limit) {
			continue;
		}
		vec3 hit = eye + ray * depth;
		float r = length(hit);
		if (r > 5.6 || r < 1.0) {
			continue;
		}
		float transverse = dot(hit, direction) / r;
		float axial = dot(hit, magnetic_axis) / r;
		float phase = dipole_wave(index, axial, arc.x);
		float line = dipole_radius(index, arc.y, transverse, phase);
		float distance_to_arc = (r - line) * inversesqrt(1.0 + 4.0 * axial * axial / max(0.04, transverse * transverse));
		if (abs(distance_to_arc) > 0.25) {
			continue;
		}
		float facing = smoothstep(0.025, 0.39, abs(denom));
		float aa = footprint * depth / (length(eye) * (0.26 + abs(denom)));
		// Only motion perpendicular to the arc softens it. Follow the
		// intersection with its rotating plane during the shutter interval.
		vec3 spin_velocity = vec3(-hit.z, 0.0, hit.x);
		vec3 drift = ray * (dot(normal, spin_velocity) / denom) - spin_velocity;
		vec3 local = hit / r;
		vec3 across = normalize(local - 2.0 * arc.y * transverse * (direction - transverse * local) / r);
		float sweep = min(0.041, abs(dot(drift, across)) * angular_exposure * 0.36);
		float width = 0.0041 + 0.0021 * arc.x;
		float soft = sqrt(width * width + aa * aa + sweep * sweep);
		float a = plasma(hit * 3.5 + index + 0.26 * age);
		float b = plasma(hit * 11.7 + a * 1.1 - 0.44 * age);
		float d = distance_to_arc + 0.035 * (a - 0.5) + 0.013 * (b - 0.5);
		float braid = 0.042 * sin(phase * 2.7 + a * 2.5) + 0.021 * sin(phase * 4.4);
		float wire = gaussian(d / soft) + 0.55 * gaussian((d + braid - 0.05) / soft);
		float cloud = gaussian(d / 0.054) * (0.072 + 0.41 * b * b);
		float stream = 0.5 + 0.5 * sin(phase * 1.9 + 3.71 * a);
		float value = (wire * width / soft + cloud) * (0.11 + b * b + 0.61 * stream * stream);
		value *= facing * (1.0 - smoothstep(4.7, 5.6, r)) * smoothstep(0.0, 0.19, transverse);
		value *= smoothstep(0.0, 0.055, limit - depth) * smoothstep(0.01, 0.37, depth);
		vec3 tint = mix(vec3(0.055, 0.45, 1.0), vec3(0.52, 0.147, 0.96), arc.x);
		light += tint * value;
	}
	return light * (1.0 - smoothstep(0.046, 0.27, footprint));
}
