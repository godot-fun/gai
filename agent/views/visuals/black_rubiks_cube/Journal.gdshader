shader_type spatial;
render_mode unshaded;

#include "res://agent/views/visuals/black_rubiks_cube/Chromium.gdshaderinc"

varying vec3 point;
varying vec3 outward;
varying vec3 front;

void vertex() {
	point = normalize(VERTEX);
	outward = normalize(MODELVIEW_MATRIX[0].xyz);
	front = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec3 ray = reflect(-VIEW, normalize(NORMAL));
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float skylight;
	float key;
	vec3 color = chromium(ray, world, skylight, key);
	// Rays facing the pin pick up the warm inner race. The rim above
	// the outer half of the ball reflects the cold steel of the rod.
	float facing = dot(ray, outward);
	float height = dot(ray, front);
	float radial = abs(facing);
	vec3 copper = vec3(0.74, 0.412, 0.148) * (0.53 + 0.72 * key);
	vec3 nickel = vec3(0.42, 0.48, 0.52) * (0.38 + 0.77 * skylight);
	vec3 sides = mix(copper, nickel, smoothstep(-0.1, 0.1, facing));
	float wall = smoothstep(0.1, 0.85, radial) * (1.0 - smoothstep(0.18, 0.62, height));
	color = mix(color, sides, wall);
	color += vec3(0.56, 0.66, 0.77) * stripe(height + 0.03, 0.22);
	color *= (0.32 + 0.68 * smoothstep(-0.58, 0.49, height));
	ALBEDO = color * (0.22 + 0.78 * smoothstep(0.18, 0.73, normalize(point).z));
}
