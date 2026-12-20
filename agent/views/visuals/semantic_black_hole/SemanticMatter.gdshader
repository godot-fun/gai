shader_type canvas_item;
render_mode unshaded, blend_add;

#include "res://agent/views/visuals/semantic_black_hole/BlackHoleCommon.gdshaderinc"

uniform float span = 900.0;
uniform float infall_progress = 1.0;
uniform sampler2D glyphs : filter_linear_mipmap, repeat_disable;

varying flat vec3 tint;
varying flat float intensity;
varying flat float symbol;
varying flat float diffraction;

vec4 random4(vec2 seed) {
	vec4 m = fract(seed.xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	m += dot(m, m.wzxy + 33.33);
	return fract((m.xxyz + m.yzzw) * m.zywx);
}

// For the sparks we need the forward projection. The first-order bending term
// raises the receding edge of the orbit above the shadow, just like the gas.
vec2 projected(float angle, float r, float height) {
	float z = sin(angle) * cos(inclination) - height * sin(inclination);
	vec2 q = vec2(cos(angle), sin(angle) * sin(inclination) + height * cos(inclination));
	float extra = 0.38490018 * (1.0 - z) * (1.0 - z);
	return q * sqrt(r * r + r * extra / max(dot(q, q), 0.0001)) * horizon;
}

// A tilted logarithmic spiral draws several initially separated syllables into
// the same current. A letter loses its shape and becomes a thin hot line.
vec2 infall(float progress, float lane, float depth) {
	float radius = 0.12 + 0.99 * pow(1.0 - progress, 0.78);
	float theta = lane - 1.70 * log(radius) + 0.064 * age + collapse() * 3.0;
	float tilt = 0.57 + depth * 0.33 + 0.15 * sin(0.12 * age + lane);
	vec2 pos = vec2(cos(theta), sin(theta) * tilt) * radius;
	pos.y += depth * 0.15 * radius;
	return pos * (1.0 - collapse());
}

void vertex() {
	float i = float(INSTANCE_ID);
	vec2 seed = vec2(mod(i, 127.0), floor(i / 127.0));
	vec4 a = random4(seed + 2.17);
	vec4 b = random4(seed + 43.526);
	float flicker = 0.68 + 0.32 * sin(age * (1.1 + 2.3 * b.x) + b.w * 157.0);
	float mass = pow(a.w, 7.0);
	float diameter = max(2.8, span * (0.0021 + 0.0033 * mass));
	vec2 dimensions = vec2(diameter);
	vec2 point;
	vec2 tangent = vec2(1.0, 0.0);
	float flux = 0.0;
	symbol = -1.0;
	diffraction = 0.0;

	if (completion >= 0.57) {
		// Reuse the same grains after collapse. The hottest ones leave first, with
		// long streaks that shorten as they slow. Most stay in the old disk plane.
		float delay = 0.127 * b.z * b.z;
		float flight = clamp((completion - 0.57 - delay) / (0.43 - delay), 0.0, 1.0);
		float spread = 1.0 - exp(-3.8 * flight);
		float speed = 0.041 + 0.83 * pow(a.x, 2.18);
		float angle = TAU * a.y + 0.23 * sin(7.0 * TAU * a.y) + 0.52 * spread * speed;
		float thickness = 0.29 + 0.75 * pow(b.x, 2.0);
		vec2 dir = vec2(cos(angle), sin(angle) * thickness);
		point = dir * spread * speed;
		tangent = normalize(dir);
		float trail = speed * (1.0 - spread) * (0.089 + 0.092 * b.w);
		dimensions.x += span * trail;
		tint = mix(ice(), finale_color(), smoothstep(-0.61, 0.56, sin(angle * 3.0) + b.w - 0.47));
		tint = mix(tint, error_color.rgb, error_completion * 0.80);
		flux = (0.15 + 0.83 * mass) * smoothstep(0.0, 0.075, flight);
		flux *= 1.0 - smoothstep(0.29, 0.98, flight + 0.19 * b.y);
		flux *= 1.0 - smoothstep(0.22, 0.52, a.z);
		// The same letters that fell in resolve again as the ejecta slow down.
		if (i >= 20480.0 && i < 24576.0 && a.z < 0.043 && a.x > 0.46) {
			float open = smoothstep(0.12, 0.42, flight);
			symbol = floor(256.0 * b.w);
			dimensions = vec2(max(10.0, span * (0.012 + 0.013 * b.z)));
			dimensions *= vec2(2.4 - 1.4 * open, 0.05 + 0.95 * open);
			flux = open * (0.43 + 0.61 * b.x) * (1.0 - smoothstep(0.48, 0.97, flight));
		}
	} else if (i < 1280.0) {
		float side = a.x < 0.57 ? -1.0 : 1.0;
		float progress = fract(a.y + age * (0.75 + 0.95 * b.z));
		float d = progress * max(0.06, jet_reach() - horizon);
		float radial = (b.x - 0.5) * (0.035 + d * (0.08 + 0.55 * b.y));
		point = vec2(jet_midline(d, side) + radial, side * (horizon + d));
		tangent = normalize(vec2(radial * 1.8, side));
		tint = mix(jet_color(side), vec3(1.0, 0.92, 0.81), b.w);
		dimensions.x += span * (0.005 + 0.028 * mass);
		flux = sin(PI * progress) * jet_energy * (0.22 + 0.53 * a.z);
		flux *= 1.0 - smoothstep(0.0, 0.36, completion);
		if (a.z < 0.021) {
			symbol = floor(256.0 * b.w);
			dimensions = vec2(max(10.0, span * (0.011 + 0.005 * b.y)));
			flux *= 2.6 * smoothstep(0.11, 0.44, progress);
		}
	} else if (i < 4096.0) {
		// Distant, slowly falling stellar light. Keep the very brightest stars rare.
		float radius = sqrt(fract(a.x - age * (0.004 + 0.004 * b.x)));
		float angle = a.y * TAU + 0.12 / max(radius, 0.06) + 0.017 * age;
		point = vec2(cos(angle), sin(angle)) * radius * (1.0 - collapse());
		tint = mix(ice(), vec3(1.0, 0.68, 0.39), smoothstep(0.5, 0.94, b.y));
		tint = mix(tint, vec3(0.96, 0.96, 1.0), 0.51 * b.z);
		flux = (0.16 + 0.78 * mass) * (1.0 - smoothstep(0.52, 0.99, radius));
		flux *= smoothstep(horizon, horizon + 0.20, radius);
		if (a.w > 0.993) {
			diffraction = 1.0;
			dimensions = vec2(max(18.0, span * 0.055));
			flux *= 1.5;
		}
	} else if (i < 20480.0) {
		// Each small knot shares an orbit. A short exposure stretches the fastest
		// grains along its actual projected tangent, including across the far arch.
		vec4 knot = random4(vec2(floor(i / 32.0), 12.23));
		float r = 1.47 + 5.65 * knot.x + 0.41 * (a.x - 0.5);
		float angle = knot.y * TAU + orbit_time * 2.04 / pow(1.47 + 5.65 * knot.x, 1.5);
		angle += (a.y - 0.5) * (0.21 + knot.w * 1.13);
		float height = (b.y - 0.5) * (0.031 + 0.18 * pow(b.z, 3.0)) + 0.043 * sin(knot.z * 75.0 + angle);
		point = projected(angle, r, height);
		vec2 travel = projected(angle + 0.01, r, height) - point;
		tangent = normalize(travel + vec2(0.000001, 0.0));
		dimensions.x += min(0.033, length(travel) * 3.6 * mass) * span;
		tint = mix(vec3(1.0, 0.34, 0.10), ice(), smoothstep(-0.4, 0.3, cos(angle)));
		tint = mix(tint, vec3(1.0, 0.93, 0.74), 0.63 * b.x);
		flux = (0.18 + 0.75 * mass) * (0.36 + 0.67 * disk_energy);
		flux *= 1.0 - smoothstep(4.2, 7.4, r);
		flux *= 0.38 + 0.74 * knot.z;
	} else if (i < 20992.0) {
		// One new entry draws two staggered trains of type around the shadow.
		// A train has twelve letters, a luminous head and a wake of loose grains.
		float arm = step(20736.0, i);
		float index = mod(i, 256.0);
		float lag = index < 12.0 ? index / 12.0 : a.x * a.x;
		float progress = clamp(infall_progress * 1.4 - lag * 0.265 - arm * 0.135, 0.0, 1.0);
		float lane = PI * arm - 0.34 - 0.064 * age + 0.12 * sin(0.32 * age);
		float depth = 0.42 - 0.68 * arm;
		point = infall(progress, lane, depth);
		vec2 motion = infall(min(progress + 0.002, 1.0), lane, depth) - point;
		tangent = normalize(motion + vec2(0.000001, 0.0));
		tint = mix(ice(), vec3(1.0, 0.45, 0.10), arm);
		tint = mix(tint, vec3(1.0, 0.94, 0.83), 0.47 * (1.0 - lag));
		if (index < 12.0) {
			float stretch = smoothstep(0.69, 0.93, progress);
			dimensions = vec2(max(11.0, span * 0.024)) * vec2(1.0 + 1.4 * stretch, 1.0 - 0.92 * stretch);
			symbol = floor(256.0 * b.w);
			flux = 1.57 - lag;
		} else {
			point += (b.xy - 0.5) * (0.007 + 0.057 * lag) * (1.0 - collapse());
			dimensions.x += span * (0.002 + 0.018 * mass);
			flux = (0.22 + 0.32 * mass) * (1.0 - lag);
		}
		flux *= smoothstep(0.07, 0.31, progress) * (1.0 - smoothstep(0.84, 1.0, progress));
	} else if (i < 24576.0) {
		vec4 group = random4(vec2(floor(i / 64.0), 4.37));
		float progress = fract(a.x + orbit_time * (0.050 + 0.044 * group.z));
		float lane = (group.x > 0.5 ? PI : 0.0) - 0.88 + (group.y - 0.5) * 1.71;
		float depth = 2.0 * group.w - 1.0;
		point = infall(progress, lane, depth);
		vec2 motion = infall(min(progress + 0.002, 1.0), lane, depth) - point;
		tangent = normalize(motion + vec2(0.000001, 0.0));
		point += (b.xy - 0.5) * (0.009 + 0.19 * pow(b.z, 4.0)) * (1.0 - collapse());
		tint = mix(vec3(1.0, 0.46, 0.14), ice(), smoothstep(-0.28, 0.25, point.x));
		tint = mix(tint, vec3(1.0, 0.95, 0.89), 0.32 * a.y);
		dimensions.x *= 1.1 + 7.0 * mass * progress;
		flux = (0.15 + 0.71 * mass) * (0.43 + 0.86 * context_density);
		if (a.z < 0.043) {
			float stretch = smoothstep(0.64, 0.94, progress);
			symbol = floor(256.0 * b.w);
			dimensions = vec2(max(12.0, span * (0.013 + 0.014 * a.y)));
			dimensions *= vec2(1.0 + stretch * 2.4, 1.0 - 0.92 * stretch);
			flux = (0.48 + 0.83 * context_density) * (0.34 + 0.49 * a.w);
		}
		flux *= smoothstep(0.0, 0.34, progress) * (1.0 - smoothstep(0.87, 1.0, progress));
	} else {
		// Three independent paths, with just the foreground satellite labelled.
		int path = int((i - 24576.0) / 512.0);
		vec4 packet = vec4(gate, return_progress, success_return);
		if (path > 0) {
			packet = echoes[path - 1];
		}
		float lag = a.x * a.x;
		float tail = 1.0 - smoothstep(0.87, 1.0, packet.z);
		float t = max(0.0, packet.z - lag * 0.30 * tail);
		vec2 position = transfer_point(packet.xy, t);
		vec2 motion = transfer_point(packet.xy, t + 0.002) - position;
		point = to_disk(position + (b.xy - 0.5) * (0.004 + 0.030 * lag * tail));
		tangent = to_disk(normalize(motion + vec2(0.000001, 0.0)));
		dimensions.x += span * 0.012 * a.z;
		tint = mix(success_color.rgb, vec3(0.95, 1.0, 0.84), 0.62 * a.y);
		flux = (0.16 + 0.62 * mass) * packet.w * (1.0 - lag) * smoothstep(0.0, 0.125, t);
		if (path == 0 && a.z < 0.4) {
			float angle = b.w * TAU + age * (1.26 + a.y * 1.73);
			vec2 dir = vec2(cos(angle), sin(angle));
			point = to_disk(gate + dir * (0.041 + 0.044 * lag) * gate_open);
			tangent = to_disk(perpendicular(dir));
			tint = gate_color.rgb;
			flux = gate_open * (0.78 - 0.58 * lag);
		}
	}
	if (completion < 0.57) {
		if (i < 24576.0) {
			flux *= smoothstep(horizon, horizon * 1.25, length(point));
		}
		flux *= smoothstep(0.0, 0.75, age) * (1.0 - smoothstep(0.40, 0.57, completion));
	}
	if (failure_shock > 0.0) {
		float distance_from_front = length(point) - horizon - 0.59 * (1.0 - failure_shock);
		float hit = bell(distance_from_front * 16.0) * failure_shock;
		point += hit * (a.xy - 0.5) * 0.086;
		tint = mix(tint, error_color.rgb, hit);
		flux *= 1.0 + hit * 1.4;
	}
	intensity = flux * flicker;
	vec2 corner = (UV - 0.5) * dimensions;
	vec2 local = point * span + tangent * corner.x + perpendicular(tangent) * corner.y;
	VERTEX = flux > 0.001 ? axis * local.x + perpendicular(axis) * local.y : vec2(0.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float d = dot(q, q);
	float profile = exp(-d * 6.5);
	if (symbol >= 0.0) {
		vec2 cell = vec2(mod(symbol, 16.0), floor(symbol / 16.0));
		profile = texture(glyphs, (cell + UV) / 16.0).a;
	} else if (diffraction > 0.0) {
		float cross_light = exp(-abs(q.x * q.y) * 370.0 - 6.0 * sqrt(d));
		profile = exp(-d * 450.0) + 0.67 * cross_light + 0.083 * profile;
	}
	COLOR = vec4(tint, profile * intensity);
}
