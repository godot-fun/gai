shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform vec3 tint : source_color;
uniform float phase;
uniform bool daylight;
varying vec3 local;
varying flat vec2 identity;

void vertex() {
	local = VERTEX;
	identity = INSTANCE_CUSTOM.xy;
}

// The uncommitted stop is a hollow shell around the actual spindle. A
// travelling arc points toward the new stop while the wire remains visible.
void fragment() {
	float t = phase * 3.39 + identity.y * 0.75;
	float angle = atan(local.z, local.x + 0.00001);
	float facing = max(0.0, dot(normalize(NORMAL), VIEW));
	float rim = pow(1.0 - facing, 1.96);
	float grain = stone_noise(vec2(angle * 17.0, local.y * 95.0 - phase * 5.4));
	float seam = abs(local.y);
	float wire = 1.0 - smoothstep(0.004, 0.005 + fwidth(local.y), seam);
	float pole = smoothstep(0.169, 0.185, seam);
	float curl = angle * 2.0 + t + local.y * 4.33;
	float spark = pow(0.5 + 0.5 * sin(curl), 13.0);
	float wave = exp(-abs(local.y - 0.18 * sin(t)) * 56.0);
	float flame = (0.24 + 0.76 * spark) * (wave + 0.86 * wire);
	float frost = smoothstep(0.73, 0.97, grain) * (0.27 + 0.65 * spark);
	vec3 mist = mix(vec3(0.045, 0.879, 0.932), tint, 0.24);
	vec3 silver = vec3(0.78, 1.0, 0.98);
	if (daylight) {
		mist = vec3(0.014, 0.332, 0.388);
		silver = vec3(0.021, 0.508, 0.532);
	}
	vec3 light = daylight ? vec3(0.76, 0.387, 0.076) : vec3(1.0, 0.92, 0.57);
	vec3 color = mix(mist, silver, 0.19 * wire + 0.79 * rim + 0.73 * flame);
	ALBEDO = mix(color, light, max(pole, wire * 0.69) * (0.45 + 0.55 * identity.x)) + frost;
	float body = 0.11 + 0.05 * sin(t) + 0.17 * identity.x;
	ALPHA = min(0.96, body + rim + 0.47 * wire + frost + 0.47 * flame + 0.54 * pole);
}
