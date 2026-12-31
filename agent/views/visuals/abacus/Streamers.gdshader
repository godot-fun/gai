shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform sampler2D spine : filter_linear, repeat_disable;
uniform float phase;
uniform float wind;
uniform float contact;
uniform bool jade;
uniform bool daylight;
uniform vec2 boundary;
varying vec2 plane;
varying float twist;
varying float along;
varying flat float lane;

// A loose braid sheds from the mane. Each strip turns through the
// transported frame of the spine, disappearing behind the folds of the
// dragon, then uncoils in free air beyond the last vertebra.
void vertex() {
	lane = float(INSTANCE_ID);
	float side = jade ? -1.0 : 1.0;
	float v = UV.y * 2.0 - 1.0;
	along = 0.42 + UV.x * (16.82 + 0.83 * cos(lane * 1.73));
	float u = (clamp(along / 14.0, 0.0, 1.0) * 127.0 + 0.5) / 128.0;
	vec4 spine_point = textureLod(spine, vec2(u, 1.0 / 6.0), 0.0);
	vec3 axis = normalize(textureLod(spine, vec2(u, 0.5), 0.0).xyz);
	vec3 up = textureLod(spine, vec2(u, 5.0 / 6.0), 0.0).xyz;
	vec3 across = normalize(cross(axis, up));
	float free = max(0.0, along - 14.0);
	float lift = smoothstep(0.07, 2.16, along);
	float pulse = smoothstep(0.0, 0.22, contact) * exp(-max(0.0, contact - 0.28) * 2.83);
	float wave = along * 0.84 - 3.94 * phase + 1.34 * lane;
	float lag = sin(wave * 0.61 + 1.27 * cos(phase * 1.89 - along * 0.53));
	twist = side * (wave + 0.62 * lag + 0.84 * sin(phase * 0.89 - along * 0.54) + 0.94 * pulse);
	vec3 outward = cos(twist) * up + sin(twist) * across;
	vec3 normal = cross(outward, axis);
	float arch = 0.55 + 0.16 * cos(wave) + 0.18 * lag + 0.21 * wind;
	float radius = mix(0.22, arch, lift) + 0.072 * free * free;
	float breadth = (lane < 2.0 ? 0.193 : 0.073) * (0.62 + 0.49 * sin(2.1 * twist + 0.68 * phase));
	breadth *= (0.67 + 0.34 * wind) * (1.0 - smoothstep(13.0, 17.5, along));
	float flap = 0.73 * sin(wave * 1.04 + 1.35 * lag);
	vec3 strap = outward * (radius + breadth * v * cos(flap)) + normal * breadth * v * sin(flap);
	vec3 p = spine_point.xyz + (strap - axis * free) * spine_point.w;
	plane = p.xy;
	VERTEX = CAMERA_VISIBLE_LAYERS == 1u ? vec3(0.0) : p;
}

void fragment() {
	float v = UV.y * 2.0 - 1.0;
	float x = UV.x;
	vec2 margin = boundary - abs(plane);
	float fade = smoothstep(0.0, 0.18, x) * (1.0 - smoothstep(0.68, 0.993, x));
	fade *= smoothstep(0.12, 0.78, min(margin.x, margin.y));
	float vein = along * 2.34 - 9.71 * phase + 4.2 * lane;
	float shimmer = 0.5 + 0.5 * cos(twist * 1.63 + 0.54 * v);
	float foil = pow(shimmer, 4.0);
	float tracer = exp(-abs(sin(0.34 * vein + 0.16 * v)) * 5.52);
	float wave = exp(-abs(along - 18.12 * (contact - 0.079)) * 0.71);
	float fibre = stone_noise(vec2(vein * 0.53, 12.1 * v));
	float hem = 1.0 - smoothstep(0.024, 0.105 + fwidth(v), abs(abs(v) - 0.83));
	float ribs = pow(max(0.0, sin(43.2 * v + 1.7 * cos(vein * 0.41))), 6.0);
	float weave = (1.0 - v * v) * (0.13 + 0.26 * fibre + 0.14 * ribs);
	vec3 shade = jade ? vec3(0.012, 0.246, 0.47) : vec3(0.87, 0.077, 0.014);
	vec3 face = jade ? vec3(0.023, 0.942, 0.872) : vec3(1.0, 0.602, 0.08);
	vec3 edge = jade ? vec3(0.91, 1.0, 0.75) : vec3(1.0, 0.917, 0.562);
	vec3 silk = mix(shade, face, 0.23 + 0.7 * shimmer);
	silk = mix(silk, edge, clamp(0.63 * hem + 0.29 * foil + 0.21 * tracer + wave, 0.0, 1.0));
	float light = weave * (0.58 + foil) + 0.68 * hem + 0.24 * tracer + 0.27 * wave;
	ALBEDO = daylight ? mix(silk, shade, 0.18) : silk;
	ALPHA = clamp(fade * wind * light, 0.0, 0.93);
}
