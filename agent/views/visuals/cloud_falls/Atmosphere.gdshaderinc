#include "Survey.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float span = 1.0;
uniform float elapsed;
uniform float flow;
uniform vec4 activity;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.0,1.0);
}

// All volumes use the same orthographic rays, in the survey coordinates
// of the unscaled valley. Positive Z points towards the waterfall.
vec3 valley_space(vec3 v) {
	return vec3((v.x-v.z)*0.70710678/span,v.y,(v.x+v.z)*0.70710678);
}

vec3 surface_point(vec2 uv, float depth, mat4 inverse_projection, mat4 inverse_view) {
	vec3 ndc = vec3(uv*2.0-1.0,depth);
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ndc.z = ndc.z*2.0-1.0;
	#endif
	vec4 view = inverse_projection*vec4(ndc,1.0);
	return valley_space((inverse_view*vec4(view.xyz/view.w,1.0)).xyz);
}
