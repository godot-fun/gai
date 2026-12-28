#include "res://agent/views/visuals/murmuration/MurmurationRig.gdshaderinc"

uniform sampler2D rest_map : filter_nearest, repeat_disable;
uniform sampler2D grid_map : filter_nearest, repeat_disable;
uniform vec4 poses[36]; // duet, duet 1/48 s earlier, final ascent and its earlier pose
uniform vec4 trails[36]; // paired tips at 16 Hz, interleaved by partner
uniform float duet;
uniform float duet_rate;

vec3 rest_point(int index) {
	int width = textureSize(rest_map, 0).x;
	return texelFetch(rest_map, ivec2(index % width, index / width), 0).xyz;
}

// Sample a continuous surface on a particular feather, even as the flock
// breathes along its length. The table holds grid origin, rows, columns, ID.
vec3 surface_point(vec4 grid, vec2 uv, out vec3 normal) {
	vec2 cell = uv * grid.yz;
	ivec2 ij = ivec2(min(floor(cell), grid.yz - 1.0));
	vec2 f = cell - vec2(ij);
	int stride = int(grid.z) + 1;
	int offset = int(grid.x) + stride * ij.x + ij.y;
	vec3 a = rest_point(offset);
	vec3 b = rest_point(offset + stride);
	vec3 c = rest_point(offset + 1);
	vec3 d = rest_point(offset + stride + 1);
	vec3 lengthwise = mix(b - a, d - c, f.y);
	vec3 across = mix(c - a, d - b, f.x);
	normal = normalize(cross(lengthwise, across) + vec3(0.0, 0.0, 1e-10));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 project_swift(int start, vec3 p, inout vec3 n, int segment, float serial, vec2 uv) {
	vec4 x = poses[start];
	vec4 y = poses[start + 1];
	vec4 z = poses[start + 2];
	pose_swift(p, n, uv, segment, serial, poses[start + 3], poses[start + 4], poses[start + 5]);
	mat3 frame = mat3(x.xyz, y.xyz, z.xyz);
	vec3 relative = frame * p;
	n = normalize(frame * n);
	relative.xy *= 1.0 / (1.0 - 0.41 * relative.z / canvas.z);
	return vec3(x.w, y.w, z.w) + relative;
}

// The cool bird and its copper companion have the same anatomy. Their
// glancing light travels across the vanes at different points of the stroke.
vec4 duet_light(int segment, float serial, vec2 uv, vec3 rest, vec3 n, float partner, float phase) {
	float span = abs(rest.y);
	float flash = 0.5 + 0.5 * sin(span * 8.1 - 3.14 * motion.x + phase * 0.18 + partner * 2.1);
	float vane = 0.5 + 0.5 * sin(serial * 3.7);
	float key = abs(dot(n, vec3(-0.41, -0.77, 0.483)));
	float rim = 1.0 - abs(n.z);
	float spine = 1.0 - smoothstep(0.008, 0.111, abs(uv.y));
	float tip = smoothstep(0.73, 0.99, uv.x);
	float glow = smoothstep(0.68, 1.0, flash) * (0.3 + key * 0.7);
	vec3 dusk = mix(shadow_color.rgb * 0.71, sun_color.rgb * vec3(0.94, 0.40, 0.46), partner);
	vec3 noon = mix(plume_color.rgb, sun_color.rgb, partner) * (ink ? 0.92 : 1.12);
	vec3 gold = mix(sun_color.rgb, vec3(1.0, 0.91, 0.71), partner);
	vec3 pearl = mix(pearl_color.rgb, gold, partner * 0.17);
	if (ink) {
		dusk *= 0.77;
		pearl = mix(pearl_color.rgb, dusk, 0.37);
		gold = mix(sun_color.rgb, dusk, partner * 0.60);
	}
	float shade = clamp(0.22 + 0.52 * key + 0.18 * vane + 0.12 * glow - 0.41 * uv.x, 0.0, 1.0);
	vec3 c = mix(dusk, noon, shade);
	float alpha = 1.32;
	if (segment == BODY || segment == BILL || segment == EYE) {
		float throat = smoothstep(0.12, 0.24, rest.x);
		float band = 1.0 - smoothstep(0.0, 0.052, abs(rest.x - 0.124 + 0.14 * rest.z));
		c = mix(noon, pearl, clamp(0.84 * rim + band + 0.17 * flash, 0.0, 1.0));
		c = mix(c, gold, throat * (0.51 + 0.38 * key));
		float collar = 1.0 - smoothstep(0.008, 0.032, abs(rest.x - 0.146 + 0.17 * rest.z));
		c = mix(c, pearl, collar);
		float brow = length((rest.xz - vec2(0.262, 0.060)) * vec2(0.89, 1.0));
		float socket = smoothstep(0.014, 0.027, brow + 0.81 * max(0.0, 0.056 - abs(rest.y)));
		c = mix(c, vec3(ink ? 0.13 : 1.0), 0.72 * (1.0 - smoothstep(0.02, 0.042, brow)));
		alpha = segment == EYE ? 0.0 : socket * (1.57 + 0.36 * collar);
		if (segment == BILL) {
			c = gold;
			alpha = 1.82;
		}
	} else if (segment == WING) {
		c = mix(noon, pearl, smoothstep(0.03, 0.97, cos(TAU * uv.y)) * 0.89);
		c = mix(c, gold, 0.71 * glow * rim);
	} else {
		float sheen = 0.29 * rim + 0.71 * spine + 0.48 * glow;
		c = mix(c, pearl, clamp(sheen, 0.0, 1.0));
		float accent = tip * (0.34 + 0.52 * vane) + glow * spine * 0.65;
		if (segment == REMEX || segment == TAIL) {
			accent += 0.46 * smoothstep(0.58, 1.03, span);
			alpha += 1.12 * tip + 0.86 * spine;
		} else {
			accent *= 0.29;
		}
		c = mix(c, gold, min(1.0, accent));
	}
	if (!ink) {
		c = mix(c, vec3(1.0, 0.98, 0.93), 0.67 * glow * (0.52 + 0.48 * spine));
	}
	return vec4(c, alpha);
}

vec2 trail_sample(int row, float side) {
	vec4 v = trails[row];
	return mix(v.xy, v.zw, side);
}

// Peel a fringe of birds off each outer primary. They follow the actual
// swept arc before fanning out into a double helix behind the new formation.
vec4 slipstream(vec3 a, vec3 b, float partner, float phase, inout vec2 point, inout vec2 motion_xy) {
	float side = step(0.5, a.y);
	float age = a.z + 0.071 * sin(PI * a.z) * sin(phase + motion.x * 1.94);
	float f = age * 17.0;
	int i = min(16, int(f));
	int row = 2 * i + int(partner);
	vec2 v0 = trail_sample(max(int(partner), row - 2), side);
	vec2 v1 = trail_sample(row, side);
	vec2 v2 = trail_sample(row + 2, side);
	vec2 v3 = trail_sample(min(34 + int(partner), row + 4), side);
	float x = f - float(i);
	vec2 c1 = 0.5 * (v2 - v0);
	vec2 c2 = v0 - 2.5 * v1 + 2.0 * v2 - 0.5 * v3;
	vec2 c3 = 1.5 * (v1 - v2) + 0.5 * (v3 - v0);
	vec2 centre = v1 + x * (c1 + x * (c2 + x * c3));
	vec2 tangent = -(c1 + x * (2.0 * c2 + x * 3.0 * c3));
	vec2 normal = vec2(-tangent.y, tangent.x) / max(0.016 * canvas.z, length(tangent));
	float spiral = 11.4 * age - 3.13 * motion.x + 1.75 * side + PI * step(0.5, b.x);
	float curve = 0.038 * sin(spiral) + 0.027 * (b.y - 0.5);
	float spread = 0.003 + 0.017 * age + 0.056 * age * age;
	vec2 drift = normal * (curve * smoothstep(0.0, 0.57, age) + spread * (0.5 - b.y));
	drift += vec2(sin(phase), cos(phase)) * spread * (0.18 + 0.81 * b.x);
	point = centre + drift * canvas.z;
	motion_xy = tangent * 16.0;
	vec3 base = mix(plume_color.rgb, sun_color.rgb, partner);
	vec3 light = mix(base, pearl_color.rgb, 0.41 + 0.39 * cos(spiral));
	light = mix(light, sun_color.rgb, 0.52 * (1.0 - smoothstep(0.0, 0.31, age)));
	return vec4(light, (1.0 - smoothstep(0.18, 1.0, age)) * 1.35);
}

// Place a bird on the living surface and measure the motion of its patch.
vec3 fly_surface(int start, int history, vec3 a, vec3 b, float phase, out int segment, out float serial,
		out vec2 uv, out vec3 rest, out vec3 normal, out vec3 move) {
	int id = int(a.y * float(textureSize(grid_map, 0).x));
	vec4 grid = texelFetch(grid_map, ivec2(id, 0), 0);
	segment = int(grid.w) / 64;
	serial = mod(grid.w, 64.0);
	uv = b.xy;
	if (segment == REMEX || segment == TAIL) {
		// Comb the flow along the primary shafts, leaving dark, curved slits.
		uv.y += 0.136 * sin(TAU * uv.y);
	}
	uv.x += sin(PI * uv.x) * 0.108 * sin(motion.x * 2.13 + phase);
	rest = surface_point(grid, uv, normal);
	if (segment == REMEX || segment == COVERT || segment == TAIL || segment == UNDER) {
		uv.y = uv.y * 2.0 - 1.0;
	}
	vec3 previous = normal;
	vec3 p = project_swift(start, rest, normal, segment, serial, uv);
	vec3 old = project_swift(start + history, rest, previous, segment, serial, uv);
	move = (p - old) * 48.0;
	return p;
}

vec4 dance(vec3 a, vec3 b, float phase, float outer, inout vec2 pos, inout vec3 velocity, inout float depth) {
	float partner = step(0.5, a.x);
	int start = 6 * int(partner);
	int segment;
	float serial;
	vec2 uv;
	vec3 rest;
	vec3 normal;
	vec3 move;
	vec3 p = fly_surface(start, 12, a, b, phase, segment, serial, uv, rest, normal, move);
	vec2 forward = normalize(poses[start].xy);
	vec2 across = vec2(-forward.y, forward.x);
	float age = motion.x * 2.2 + phase;
	float stream = outer * outer * (0.31 + 0.69 * smoothstep(0.11, 0.64, -rest.x));
	vec2 ripple = 0.0021 * vec2(sin(age), cos(1.23 * age));
	ripple += stream * (across * 0.14 * sin(12.0 * rest.x + age) - forward * 0.45);
	p.xy += canvas.z * ripple;
	vec4 light = duet_light(segment, serial, uv, rest, normal, partner, phase);
	light.a *= clamp(length(poses[start].xyz) / canvas.z * 2.79, 0.55, 1.11);
	float shed = smoothstep(0.826, 0.889, b.z);
	if (shed > 0.0) {
		vec2 path;
		vec2 speed;
		vec4 streamer = slipstream(a, b, partner, phase, path, speed);
		p.xy = mix(p.xy, path, shed);
		move.xy = mix(move.xy, speed, shed);
		light = mix(light, streamer, shed);
	}
	// Differentiate the approach as well as both moving surfaces. This is
	// the dominant velocity while the two flocks are crossing the frame.
	float delay = 0.30 * a.z + 0.23 * outer;
	float duration = 0.81 + 0.19 * outer - delay;
	float q = clamp((duet - delay) / duration, 0.0, 1.0);
	float settle = q * q * (3.0 - 2.0 * q);
	float rate = 6.0 * q * (1.0 - q) * duet_rate / duration;
	vec2 approach = p.xy - pos;
	float direction = 0.84 * partner - 0.42;
	vec2 bank = vec2(-approach.y, approach.x) * direction;
	vec2 drift = move.xy - velocity.xy;
	pos += settle * (approach + (1.0 - settle) * bank);
	velocity.xy = mix(velocity.xy, move.xy + 0.07 * canvas.z * forward, settle);
	velocity.xy += settle * (1.0 - settle) * vec2(-drift.y, drift.x) * direction;
	velocity.xy += rate * (approach + (1.0 - 2.0 * settle) * bank);
	depth = mix(depth, clamp(0.52 + 0.75 * p.z / canvas.z + (a.z - 0.5) * 0.31, 0.0, 1.0), settle);
	return light;
}
