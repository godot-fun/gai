shader_type canvas_item;
render_mode unshaded;

#include "../VisualBlend.gdshaderinc"
#include "Light.gdshaderinc"

uniform sampler2D gallery : repeat_disable, filter_linear;
uniform vec4 lens; // eye coordinates, focal length, aspect
uniform float pool_width;

uniform float distance_along;
#include "Horizon.gdshaderinc"

vec3 lanterns(vec2 p) {
	vec3 glow = vec3(0.0);
	for (int i = 1; i <= 8; i++) {
		float z = float(i) * span - travel;
		vec2 xy = p * z + lens.xy;
		vec2 d = abs(xy) - lamp;
		float r = length(d);
		float flash = pulse(z);
		float intensity = exp(-r * 3.5) * 0.57 + exp(-r * 1.26) * 0.14;
		intensity += 0.19 * exp(-abs(d.y) * 48.0 - abs(d.x) * 1.96);
		glow += mix(brass_light(), beacon(), flash) * intensity * (1.0 + activity.z * 0.86 + flash) * exp(-0.0036 * z * z);
	}
	return glow;
}

void fragment() {
	vec2 scale = vec2(lens.w, -1.0) / lens.z;
	vec2 ray = (UV - horizon) * scale;
	float depth = lens.y / max(0.0001, -ray.y);
	vec2 floor_pos = vec2(lens.x + ray.x * depth, depth + distance_along);
	float pool = (1.0 - smoothstep(pool_width - 0.035, pool_width, abs(floor_pos.x))) * smoothstep(0.0, 0.025, -ray.y);
	vec2 d = vec2(0.0);
	if (pool > 0.0) {
		float mip = clamp(log2(depth * 0.14), 0.0, 4.0);
		float a = textureLod(grain, floor_pos * vec2(0.14, 0.48) + vec2(0.012, -0.11) * clock, mip).r;
		float b = textureLod(grain, floor_pos * vec2(0.37, 1.9) - vec2(0.015, -0.088) * clock, mip).r;
		d = vec2((a - 0.5) * 0.006, (a * 0.72 + b * 0.28 - 0.5) * 0.058);
		d *= pool * smoothstep(0.025, 0.35, -ray.y);
	}
	vec2 p = ray + d * scale;
	vec4 building = textureLod(gallery, UV + d, 0.0);
	vec2 view = vec2(p.x, mix(p.y, -p.y, pool));
	float pixel = scale.x / float(textureSize(gallery, 0).x);
	vec3 scene = building.rgb;
	if (building.a < 1.0) {
		scene += landscape(view, pixel) * (1.0 - building.a);
	}
	scene += lanterns(p);
	if (abs(p.x) < 0.16 && abs(p.y) < 0.22) {
		scene = eclipse(scene, view, pixel);
	}
	float fresnel = smoothstep(0.025, 0.68, -ray.y);
	vec3 tint = day ? vec3(0.29, 0.52, 0.60) : vec3(0.018, 0.068, 0.09);
	scene = mix(scene, tint, pool * (0.22 + 0.52 * fresnel));
	scene *= 1.0 - dot(UV - 0.5, UV - 0.5) * (day ? 0.34 : 0.78);
	vec4 reading = protected_ui(SCREEN_UV);
	COLOR = vec4(scene, COLOR.a * (1.0 - reading.a));
}
