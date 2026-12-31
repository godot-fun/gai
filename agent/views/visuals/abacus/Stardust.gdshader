shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform sampler2D arcs : filter_nearest, repeat_disable;
uniform float phase;
uniform bool daylight;
varying flat float upper;
varying flat float seed;
varying float energy;

// One camera-facing strip per moving bead. The samples are in the same
// world space as the brass frame, so the rods can pass in front of a trail.
void vertex() {
	int n = textureSize(arcs, 0).x - 1;
	int k = int(round(UV.x * float(n)));
	vec4 p = texelFetch(arcs, ivec2(k, INSTANCE_ID), 0);
	vec3 next = texelFetch(arcs, ivec2(min(n, k + 1), INSTANCE_ID), 0).xyz;
	vec3 previous = texelFetch(arcs, ivec2(max(0, k - 1), INSTANCE_ID), 0).xyz;
	vec2 delta = (VIEW_MATRIX * vec4(next - previous, 0.0)).xy;
	vec2 normal = vec2(-delta.y, delta.x) / max(0.00001, length(delta));
	upper = float((INSTANCE_ID % 7) < 2);
	seed = float(INSTANCE_ID) * 2.399963;
	energy = p.w * (1.0 - UV.x);
	vec4 eye = VIEW_MATRIX * vec4(p.xyz, 1.0);
	eye.xy += normal * (UV.y - 0.5) * (0.22 + 0.38 * energy);
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	float d = UV.y - 0.5;
	float twist = UV.x * 5.4 + phase * 3.17 + seed;
	float ridge = abs(d - 0.053 * sin(twist));
	float dust = stone_noise(vec2(UV.x * 24.0, d * 16.0 + seed));
	float flecks = smoothstep(0.784, 0.927, dust);
	float thread = exp(-ridge * 47.0) + 0.39 * exp(-abs(d + 0.116 * cos(twist)) * 62.0);
	float halo = exp(-abs(d) * 9.6);
	float light = 0.5 * thread + 0.39 * halo + 0.96 * flecks;
	vec3 hot = daylight ? vec3(0.81, 0.38, 0.057) : vec3(1.0, 0.646, 0.095);
	vec3 cool = daylight ? vec3(0.003, 0.407, 0.41) : vec3(0.039, 0.885, 0.84);
	vec3 color = mix(cool, hot, upper);
	vec3 pearl = daylight ? vec3(0.74, 0.47, 0.14) : vec3(1.0, 1.0, 0.83);
	ALBEDO = mix(color, pearl, min(1.0, 0.81 * thread + flecks));
	ALPHA = min(0.92, light * energy * (1.0 - smoothstep(0.26, 0.5, abs(d))));
}
