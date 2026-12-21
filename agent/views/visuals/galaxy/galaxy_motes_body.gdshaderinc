// Nearby stars, sampled in three nested volumes. The camera moves through
// the volumes in world space. A star wraps only beyond the spherical fade.
#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"
#include "res://agent/views/visuals/galaxy/galaxy_nursery.gdshaderinc"

uniform float uTime;
uniform float fade = 1.0;
uniform float uViewScale = 1.0;
uniform float uIntensity = 1.0;
uniform vec3 flight_position;
uniform vec3 flight_velocity;
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_forward;
uniform vec2 frame_center;
uniform float focal;
uniform int field_count;
uniform float cluster_speed;

varying vec3 v_tint;
varying float v_power;
varying float v_length;
varying float v_glare;
varying float v_sun;
varying float v_seed;
varying vec2 v_axis;
varying float v_beacon;

void vertex() {
	uint id = uint(INSTANCE_ID) + 1u;
	vec4 a = hash_seeds(hash_u(id * 0x27d4eb2fu));
	vec4 b = hash_seeds(hash_u(id * 0x165667b1u + 0x9e3779b9u));
	vec4 jitter = hash_seeds(hash_u(id + 5987u));
	float span = a.w < 0.235 ? 3.0 : (a.w < 0.60 ? 8.0 : 24.0);
	vec3 home = (a.xyz + jitter.xyz / 256.0) * span;
	vec3 d = mod(home - flight_position + span * 0.5, vec3(span)) - span * 0.5;
	vec3 view = vec3(dot(d, cam_right), -dot(d, cam_up), dot(d, cam_forward));
	vec3 motion = vec3(dot(flight_velocity, cam_right), -dot(flight_velocity, cam_up), dot(flight_velocity, cam_forward));
	bool cluster = INSTANCE_ID >= field_count;
	bool beacon = cluster && INSTANCE_ID < field_count + 6;
	if (cluster) {
		int group = (INSTANCE_ID - field_count) % 6;
		vec3 local = birth_site(group);
		if (!beacon) {
			vec3 scatter = vec3(gauss2(a.xy), gauss2(a.zw).x);
			vec3 association = hash_seeds(hash_u(uint(group) * 31u + uint(b.w * 17.0))).xyz - 0.5;
			local += (association * 0.45 + scatter * (0.14 + 0.98 * jitter.x * jitter.x)) * vec3(1.0, 0.73, 1.48);
		}
		local.xy = nursery_rotation() * local.xy;
		view = nursery_center.xyz + local;
		motion = vec3(0.0, 0.0, cluster_speed);
	}
	float depth = view.z;
	float z = max(0.045, depth);
	vec2 plane = view.xy / z;
	vec2 center = frame_center + plane * focal;
	float visibility = cluster ? nursery_light : 1.0 - smoothstep(0.34, 0.495, length(d) / span);
	visibility *= smoothstep(0.055, 0.16, depth);
	visibility *= stellar_transmission(plane);

	// Project the derivative of x/z and y/z for a short shutter exposure.
	// It vanishes at the vanishing point and increases naturally near the lens.
	vec2 velocity = (plane * motion.z - motion.xy) * focal / z;
	float speed = length(velocity);
	vec2 along = speed > 0.001 ? velocity / speed : vec2(1.0, 0.0);
	vec2 across = vec2(-along.y, along.x);
	// A few close passes resolve the photosphere. Keep these broad enough
	// to see the changing limb without turning every star into a large orb.
	float sun = step(0.978, b.w) * (1.0 - smoothstep(0.39, 1.45, z));
	if (cluster) {
		sun = 0.0;
	}
	float trail = min(speed * 0.014, uViewScale * 88.0) * (1.0 - sun * 0.83);
	float hot = pow(b.x, 7.0);
	float bright = 0.43 + 1.68 * hot;
	float scale = max(uViewScale, 0.45);
	float width = clamp((0.49 + 0.38 * hot) * (0.81 + 1.48 / (0.12 + z)), 0.5, 6.5) * scale;
	float radius = max(2.8, width * 8.4);
	radius = mix(radius, min(245.0 * scale, (17.0 + 39.0 * b.x) * scale / z), sun);
	if (cluster) {
		bright *= (0.22 + 0.5 * hot) * smoothstep(0.18, 1.1, z);
		if (beacon) {
			radius = scale * clamp(325.0 / z, 65.0, 230.0);
			bright = 1.05;
		}
	}
	vec2 corner = UV * 2.0 - 1.0;
	float extent = radius + 0.5 * trail;
	vec2 offset = along * (corner.x * extent) + across * (corner.y * radius);
	VERTEX = visibility > 0.0 ? center + offset : vec2(-2.0);
	v_length = 0.5 * trail / radius;
	vec3 cool = mix(vec3(0.25, 0.53, 1.0), vec3(0.86, 0.94, 1.0), b.y);
	vec3 warm = mix(vec3(1.0, 0.42, 0.17), vec3(1.0, 0.91, 0.73), b.y);
	v_tint = mix(cool, warm, step(0.73, b.z));
	if (cluster) {
		v_tint = beacon ? vec3(0.31, 0.76, 1.0) : mix(cool, warm, step(0.94, b.z));
	}
	v_beacon = beacon ? 1.0 : 0.0;
	float twinkle = 0.93 + 0.07 * sin(uTime * (0.6 + b.w) + 42.0 * b.z);
	v_sun = sun;
	v_seed = jitter.w;
	v_axis = along;
	v_power = visibility * fade * uIntensity * mix(bright, 0.98, sun) * twinkle / sqrt(1.0 + 2.2 * v_length);
	v_glare = smoothstep(0.5, 1.0, hot) * (1.0 - smoothstep(0.6, 5.0, z));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= 1.0 + v_length;
	vec2 q = vec2(max(abs(p.x) - v_length, 0.0), p.y);
	float r2 = dot(q, q);
	float tail = 1.0 - 0.65 * smoothstep(0.0, 0.6, v_length) * (1.0 - smoothstep(-v_length, v_length + 0.001, p.x));
	float head = exp(-r2 * 126.0) * tail;
	vec2 tip = p - vec2(v_length * 0.72, 0.0);
	float halo = dot(tip, tip);
	float haze = exp(-halo * 5.8) * (0.054 + 0.18 * v_glare);
	float rays = exp(-abs(tip.y) * 100.0) + exp(-abs(tip.x) * 88.0);
	haze += rays * exp(-halo * 6.0) * v_glare * 0.36;
	float glow = head + 0.21 * exp(-r2 * 35.0) * tail + haze;
	vec3 tint = mix(v_tint, vec3(1.0), head * 0.58);
	if (v_beacon > 0.5) {
		// Restore the telescope's axes after rotating the quad to the trail.
		vec2 u = mat2(v_axis, vec2(-v_axis.y, v_axis.x)) * tip;
		float r = length(u);
		float struts = exp(-abs(u.x) * 365.0)
			+ exp(-abs(dot(u, vec2(0.5, 0.8660254))) * 365.0)
			+ exp(-abs(dot(u, vec2(0.5, -0.8660254))) * 365.0);
		glow = 2.1 * exp(-halo * 1120.0) + 0.8 * exp(-r * 11.5) + 0.21 * exp(-r * 3.8);
		glow += 1.42 * struts * exp(-r * 5.3);
		tint = mix(v_tint, vec3(1.0), exp(-halo * 291.0));
	}
	if (v_sun > 0.001) {
		// Undo the streak rotation so the plasma does not spin with velocity.
		tip = mat2(v_axis, vec2(-v_axis.y, v_axis.x)) * tip;
		float r = length(tip);
		vec3 heat = mix(vec3(0.23, 0.59, 1.0), vec3(1.0, 0.43, 0.105), step(0.5, v_seed));
		float glow_disk = 1.0 - smoothstep(0.094, 0.122, r);
		float corona = exp(-max(0.0, r - 0.1) * 15.0);
		float plasma = 0.0;
		if (r < 0.37) {
			plasma = snoise(vec3(tip * 23.0, v_seed * 57.0 + uTime * 0.65));
			plasma += 0.33 * snoise(vec3(tip * 63.0, v_seed * 25.0 - uTime * 0.93));
		}
		float strut = (exp(-abs(tip.x) * 145.0) + exp(-abs(tip.y) * 145.0)) * exp(-r * 4.0);
		float limb = sqrt(max(0.0, 1.0 - r * r * 80.0));
		float sun = glow_disk * (0.45 + 0.25 * limb + 0.17 * plasma)
			+ corona * (0.33 + 0.16 * plasma) + 0.24 * exp(-r * 4.5) + 0.38 * strut;
		glow = mix(glow, sun * (1.0 - smoothstep(0.78, 1.0, r)), v_sun);
		tint = mix(tint, mix(heat, vec3(1.0), glow_disk * (0.23 + 0.42 * limb)), v_sun);
	}
#ifdef GALAXY_INK
	COLOR = vec4(galaxy_ink_tint(tint), min(0.76, glow * v_power * 0.82));
#else
	COLOR = vec4(tint * glow * v_power, 1.0);
#endif
}
