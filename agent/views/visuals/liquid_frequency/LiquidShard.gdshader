shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

// Each unindexed triangle supplies a face and three radial directions.
// A narrow strip at each ridge rolls towards the adjacent facet.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidState.gdshaderinc"

varying vec3 v_world;
varying vec4 v_seed;
varying vec3 v_radial;
varying vec3 v_corner;

void vertex() {
	v_seed = INSTANCE_CUSTOM;
	vec3 stretch = vec3(0.55 + v_seed.z * 0.9, 1.0 + v_seed.w * 1.8, 0.35 + v_seed.y * 0.5);
	stretch *= vec3(0.86, 0.78, 0.86);
	VERTEX *= stretch;
	v_radial = mat3(MODEL_MATRIX) * (NORMAL / stretch);
	int corner = VERTEX_ID % 3;
	v_corner = corner == 0 ? vec3(1.0, 0.0, 0.0) : (corner == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(v_world), dFdy(v_world)));
	vec3 rd = normalize(v_world - CAMERA_POSITION_WORLD);
	if (dot(n, rd) > 0.0) {
		n = -n;
	}
	vec3 span = max(fwidth(v_corner), vec3(0.0001));
	vec3 edge = v_corner / span;
	float dist = max(0.0, min(edge.x, min(edge.y, edge.z)));
	float size = 1.0 / max(span.x, max(span.y, span.z));
	float bevel = 1.0 - smoothstep(0.0, 0.62 + 0.023 * size, dist);
	vec3 radial = normalize(v_radial);
	n = normalize(mix(n, radial, 0.105 + bevel * 0.42));
	float glint = max(0.0, cos(v_seed.x * 18.84956 - u_flow * 3.0));
	float edge_light = pow(max(0.0, dot(radial, u_key_dir)), 4.0);
	float grazing = 1.0 - clamp(dot(n, -rd), 0.0, 1.0);
	vec3 col = lf_chrome(n, rd, 0.031 + 0.085 / (size + 0.1), 0.85);
	vec3 ice = vec3(0.16, 0.54, 1.0);
	float pulse = pow(glint, 14.0) * u_mode_w.z;
	col += ice * (0.012 + grazing * grazing * 0.13 + 0.34 * pulse);
	col += mix(ice, vec3(0.92, 0.97, 1.0), edge_light)
		* bevel * (0.14 + pulse + edge_light * 1.85) * smoothstep(0.1, 2.0, size);
	col += vec3(1.0, 0.44, 0.14) * u_heat * (0.3 + v_seed.w) * (0.08 + grazing * grazing * 0.89);
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}
