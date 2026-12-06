shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

// One flat-shaded crystal, drawn once per shard through a MultiMesh. The per-instance transform is
// the simulation's position + spin + size, and INSTANCE_CUSTOM carries the four seed values that
// give each shard its own stretch, so the vertex shader can deform the shared unit crystal.
//
// The normal comes from screen-space derivatives, which is what makes every facet read as a sharp
// plane even though the crystal mesh itself has no smooth normals to interpolate.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

varying vec3 v_world;
varying vec4 v_seed;

void vertex() {
	v_seed = INSTANCE_CUSTOM;
	vec3 stretch = vec3(0.55 + v_seed.z * 0.9, 1.0 + v_seed.w * 1.8, 0.35 + v_seed.y * 0.5);
	v_world = (MODEL_MATRIX * vec4(VERTEX * stretch, 1.0)).xyz;
}

void fragment() {
	if (liquid_occludes(v_world)) {
		discard;
	}
	vec3 n = normalize(cross(dFdx(v_world), dFdy(v_world)));
	vec3 rd = normalize(v_world - CAMERA_POSITION_WORLD);
	if (dot(n, rd) > 0.0) {
		n = -n;
	}
	vec3 col = lf_chrome(n, rd, 0.04, 0.82);
	float NoV = clamp(dot(n, -rd), 0.0, 1.0);
	col += vec3(1.0, 0.9, 0.8) * u_heat * (0.3 + v_seed.w) * 1.4 * (0.2 + pow(1.0 - NoV, 2.0));
	// The Compatibility renderer writes unshaded ALBEDO straight into an LDR target, so the linear
	// value is gamma encoded here and decoded again by the grading pass.
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}
