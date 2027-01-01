shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

#include "Atmosphere.gdshaderinc"

uniform sampler2D horizon : filter_linear, repeat_disable;

// Stop the shafts at the first visible ridge.
void fragment() {
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec3 point = surface_point(SCREEN_UV,depth,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	vec3 ray = valley_space(INV_VIEW_MATRIX[2].xyz);
	ray /= ray.z;
	float start = max(point.z,-1.08);
	float step_size = max(0.0,0.73-start)/20.0;
	float lit_air = 0.0;
	float shade = 0.0;
	if (depth>0.0 && point.y > -0.26 && point.y < 0.75 && step_size>0.0 && abs(point.x-point.z*ray.x) < 1.5) {
		vec3 p = point + ray*(start-point.z+0.5*step_size);
		for (int i=0; i<20; i++) {
			vec2 uv = survey_uv(from_survey(p.xz));
			vec2 field = textureLod(horizon,uv,0.0).rg;
			float clear = smoothstep(-0.018,0.032,p.y-field.x);
			float air = max(0.0,1.0-dot(p.xz*vec2(0.93,1.27),p.xz*vec2(0.93,1.27)));
			float volume = air*air*(1.0-smoothstep(0.18,0.75,p.y))*smoothstep(-0.04,0.04,p.y);
			// Project the cloud gaps along the light vector. Each shaft
			// is interrupted exactly where the baked ridge blocks it.
			vec2 gap = vec2(p.x-1.26*p.y,p.z+0.76*p.y);
			vec2 drift = vec2(flow*0.025+0.005*elapsed,0.0);
			vec2 wind_uv = gap*vec2(0.76,0.12)+vec2(0.61,0.31)-drift;
			float opening = textureLod(horizon,1.0-abs(fract(wind_uv*0.5)*2.0-1.0),0.0).g;
			clear *= (0.16+2.08*smoothstep(0.40,0.74,opening));
			float scatter = volume*(0.34+field.y)*step_size;
			lit_air += scatter*clear;
			shade += scatter*(1.0-min(1.0,clear));
			p += ray*step_size;
		}
	}
	float haze = shade*(0.17+activity.x*0.12);
	float light = lit_air*(1.20+0.12*sin(0.46*elapsed)+0.26*activity.y);
	float weight = light+haze;
	ALBEDO = (vec3(1.0,0.77,0.54)*light+vec3(0.38,0.53,0.77)*haze)/max(0.0001,weight);
	ALPHA = 1.0-exp(-weight);
}
