shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

varying vec3 point;
varying flat vec3 tip;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 q = VERTEX;
	q.x += q.y * q.y * 0.088 * sin(0.4 * root.z + 1.47 * dive_time + 3.28 * q.y);
	point = (MODEL_MATRIX * vec4(q, 1.0)).xyz;
	point.y += bed(root.xz) - 0.24;
	float tint = fract(0.814 * float(INSTANCE_ID));
	tip = mix(vec3(1.0, 0.21, 0.09), vec3(0.86, 0.193, 0.72), tint);
	if (tint > 0.71) {
		tip = vec3(0.07, 0.94, 0.84);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point, 1.0);
}

void fragment() {
	float echo = tide_light(point);
	float rim = smoothstep(0.32, 1.0, UV.x);
	float star = smoothstep(0.88, 1.0, UV.x);
	float glint = 0.5 + 0.5 * cos(13.4 * point.x + dive_time * 2.7);
	vec3 branch = day ? vec3(0.021, 0.10, 0.17) : vec3(0.016, 0.017, 0.083);
	branch += tip * (0.16 + 0.33 * rim + 0.64 * star * glint) * (0.46 + 0.54 * rim + 0.85 * echo);
	branch *= 1.0 - 0.24 * abs(UV.y);
	branch += mix(brass_light(), ocean_light(), 0.41) * star * (0.26 + 0.81 * echo);
	vec3 ray = point - CAMERA_POSITION_WORLD;
	ALBEDO = mix(branch, ocean_haze(normalize(ray).y), 0.15 + 0.64 * smoothstep(28.0, 62.0, length(ray)));
}
