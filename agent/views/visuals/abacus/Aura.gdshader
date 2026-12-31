shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

uniform vec4 shock;
uniform vec2 field;
uniform vec3 gate = vec3(0.0, 0.0, 1.0);
uniform vec2 pearl_a;
uniform vec2 pearl_b;
uniform float phase;
uniform float reveal;
uniform bool daylight;
uniform bool foreground;
uniform float over;
uniform float strike;
uniform float weave;
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform vec2 power;
uniform vec4 muzzles;
uniform float charge;
varying float exposure;

void vertex() {
	exposure = COLOR.a;
}

float wire(float d, float thickness, float pixel) {
	return 1.0 - smoothstep(thickness - pixel * 0.39, thickness + pixel * 0.85, abs(d));
}

// Each pearl is a little armillary sphere. The core occludes the back
// half of its inclined orbit. The opposite halves pass over the surface.
vec4 luminary(vec2 p, float t, float energy, float pixel, bool moon) {
	if (max(abs(p.x), abs(p.y)) > 1.6) {
		return vec4(0.0);
	}
	float r = length(p);
	float angle = atan(p.y, p.x + 0.0001);
	float radius = 0.134 + 0.023 * energy + 0.005 * sin(t * 1.23);
	float tilt = 0.48 + 0.27 * sin(t * 0.53);
	vec2 q = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * p;
	vec3 rim = moon ? vec3(0.079, 0.861, 0.832) : vec3(1.0, 0.47, 0.047);
	vec3 flare = moon ? vec3(0.65, 1.0, 0.99) : vec3(1.0, 0.91, 0.49);
	vec3 ink = moon ? vec3(0.021, 0.14, 0.33) : vec3(0.77, 0.025, 0.007);
	vec3 gilt = daylight ? vec3(0.693, 0.348, 0.082) : vec3(1.0, 0.82, 0.45);
	float surface = 1.0 - smoothstep(radius - pixel, radius + pixel, r);
	float halo = exp(-r * 6.2) * (0.83 + energy) + 0.42 * exp(-abs(r - radius) * 29.0);
	float corona = exp(-abs(r - radius) * 13.0) * pow(0.5 + 0.5 * sin(11.0 * angle - t), 3.0);
	float light = halo + 0.33 * corona;
	light += exp(-10.0 * r - abs(p.x * p.y) * 202.0) * (0.88 + energy);
	vec3 rgb = mix(ink, rim, daylight ? 0.68 : 1.0) * light;
	float alpha = light * (daylight ? 0.65 : 1.0);
	vec2 orbit = q / vec2(1.0, 0.355);
	float ring = wire(length(orbit) - 0.315, 0.008, pixel * 1.9);
	ring *= (1.0 - surface * step(q.y, 0.0)) * 0.83;
	float sweep = 0.5 + 0.5 * sin(angle * 3.0 + t * 0.83);
	ring += wire(r - 0.231, 0.005, pixel) * smoothstep(0.07, 0.52, sweep);
	float bead = length(q - 0.315 * vec2(cos(t), 0.355 * sin(t)));
	ring += wire(bead, 0.023, pixel) + 0.61 * exp(-bead * 22.0);
	if (surface > 0.0) {
		vec2 uv = p / radius;
		float depth = sqrt(clamp(1.0 - dot(uv, uv), 0.0, 1.0));
		vec2 current = uv * 2.86 - vec2(t * 0.41, depth + 0.27 * t);
		float fleck = 0.62 * stone_noise(current) + 0.38 * stone_noise(current * 2.41);
		float terminator = smoothstep(0.63, 0.99, length(uv - vec2(0.35, -0.29)));
		float heat = moon ? 0.65 * terminator + 0.32 * fleck : fleck * 0.69 + 0.53 * depth;
		vec3 core = mix(ink, rim, smoothstep(0.0, 0.52, heat));
		core = mix(core, flare, smoothstep(0.45, 0.83, heat));
		core += flare * (0.72 * pow(1.0 - depth, 2.0) + 0.23 * energy);
		core += vec3(0.97, 1.0, 0.97) * exp(-length(uv + vec2(0.36, 0.46)) * 6.52);
		rgb = mix(rgb, core, surface);
		alpha = max(alpha, surface);
	}
	rgb += gilt * ring;
	return vec4(rgb, clamp(alpha + ring, 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * field;
	vec2 delta = refract_wave(p, shock);
	p += delta;
	delta /= field;
	vec2 coord = 0.5 + (UV - 0.5 + delta - gate.xy) * gate.z;
	delta *= gate.z;
	vec4 src = texture(TEXTURE, coord);
	if (dot(delta, delta) > 0.00000016) {
		vec4 warm = textureLod(TEXTURE, coord + delta * 0.141, 0.0);
		vec4 cool = textureLod(TEXTURE, coord - delta * 0.123, 0.0);
		src = separate_channels(src, warm, cool);
	}
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float fade = smoothstep(0.0, 0.16, reveal);
	src *= smoothstep(0.0, 0.32, reveal);
	float pearl_light = max(fade, smoothstep(0.0, 0.12, phase));
	float size = 1.0 + 0.53 * charge;
	vec4 a = luminary((p - pearl_a) / size, phase * 2.3, power.x + charge, pixel / size, false) * pearl_light;
	vec4 b = luminary((p - pearl_b) / size, -phase * 2.1, power.y + charge, pixel / size, true) * pearl_light;
	// A soft cast shadow gives the sculpture some distance from the sky.
	vec2 offset = vec2(0.051, 0.116);
	float shadow = 0.0;
	for (int i = 0; i < 10; i++) {
		float angle = float(i) * 2.39996;
		vec2 tap = vec2(cos(angle), sin(angle)) * (float(i) + 0.5) * 0.014;
		shadow += texture(TEXTURE, coord - (offset + tap) * gate.z / field).a;
	}
	float alpha = src.a + (1.0 - src.a) * shadow * fade * (daylight ? 0.027 : 0.052);
	float transmitted = 1.0;
	if (strike > 0.0) { transmitted -= 0.93 * strike * texture(depth_map, coord).g; }
	vec3 rgb = src.rgb + (a.rgb + b.rgb) * transmitted;
	alpha = max(alpha, max(a.a, b.a));
	// Composite the near arc over the orrery and send the trailing
	// body behind it. The two alphas reassemble the original silhouette
	// exactly wherever there is no brass or enamel in the way.
	float dist = min(distance(p, pearl_a), distance(p, pearl_b));
	dist = min(dist, min(distance(p, muzzles.xy), distance(p, muzzles.zw)));
	float near = 1.0 - smoothstep(4.38, 6.68, dist);
	if (weave > 0.0) {
		vec4 matte = texture(depth_map, coord);
		near = mix(near, step(0.5 * matte.a, matte.r), weave * smoothstep(0.02, 0.45, matte.a));
	}
	float crossing = near * over;
	float total = exposure * alpha;
	float near_alpha = crossing * total;
	float far_alpha = (total - near_alpha) / max(0.00001, 1.0 - near_alpha);
	COLOR = vec4(rgb / max(0.001, alpha), foreground ? near_alpha : far_alpha);
}
