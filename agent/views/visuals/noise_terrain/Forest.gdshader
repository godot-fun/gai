shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, alpha_to_coverage;
#include "Valley.gdshaderinc"

uniform sampler2D horizon_map : filter_linear, repeat_disable;
uniform vec4 sites[3];
uniform int rows = 180;
varying vec3 canopy;
varying float seed;
varying float rim;

vec3 scatter(float id) {
	vec3 q = fract(vec3(id)*vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.xxy+q.yzz)*q.zyx);
}

void vertex() {
	vec3 jitter = scatter(float(INSTANCE_ID));
	vec2 cell = vec2(INSTANCE_ID % rows, INSTANCE_ID / rows);
	vec2 xz = grid_at((cell + jitter.xy)/float(rows));
	vec2 p = survey(xz);
	float h = elevation(xz);
	float slope = length(vec2(elevation(xz+vec2(0.009,0)),elevation(xz+vec2(0,0.009)))-h);
	float stand = textureLod(relief,survey_uv(xz*1.9-0.58),0.0).b;
	seed = jitter.z;
	float limit = 0.109 + 0.15*stand + 0.053*seed;
	bool terrace = false;
	for (int i=0; i<3; i++) {
		terrace = terrace || distance(p,sites[i].xy) < sites[i].z*0.91;
	}
	if (terrace || h < 0.013 || h > limit || slope > 0.015 || stand+seed*0.7 < 0.51) {
		VERTEX = vec3(0.0);
	} else {
		float size = (0.026+0.051*seed)*(1.0-0.49*smoothstep(0.09,0.29,h));
		float wind = 0.027*sin(2.3*elapsed + p.y*29.0 + p.x*8.0);
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		float v = VERTEX.y+0.5;
		VERTEX = vec3(xz.x,h*lift(p)+(v-0.16)*size,xz.y);
		VERTEX.xz = landform(xz) + drift(xz,h*lift(p));
		VERTEX += right*size*((UV.x-0.5)*0.52 + wind*v*v);
		float shadow = textureLod(horizon_map,survey_uv(xz),0.0).r;
		float sun = smoothstep(-0.025,0.022,h+size*0.45-shadow);
		rim = sun;
		vec3 fir = mix(vec3(0.011,0.074,0.118),vec3(0.04,0.24,0.22),stand);
		canopy = mix(fir,vec3(0.19,0.36,0.22),sun*0.7);
		// Golden larches grow in small groups along the lower banks.
		float autumn = grain(p*8.5+vec2(4.7,2.8)) + 0.15*jitter.x;
		float grove = smoothstep(0.78,0.91,autumn)*(1.0-smoothstep(0.09,0.22,h));
		canopy = mix(canopy,vec3(0.84,0.34+0.27*jitter.y,0.071)*(0.46+0.49*sun),grove);
		canopy += vec3(0.19,0.25,0.32)*(1.0-smoothstep(-0.8,0.48,p.y));
	}
}

void fragment() {
	float x = UV.x-0.5;
	float y = UV.y;
	float tier = fract(y*6.0 + seed*0.8 + 0.25*sign(x));
	tier = mix(tier,0.5,smoothstep(0.18,0.70,fwidth(y)*6.0));
	float width = y*(0.24+0.24*tier) + 0.011;
	width *= 1.0 - smoothstep(0.77,0.89,y);
	float cover = (max(0.016,width)-abs(x))/max(fwidth(x),0.001);
	ALPHA = clamp(0.5+cover,0.0,1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float edge = smoothstep(width*0.43,width+0.001,x);
	vec3 color = canopy*(0.59+0.47*tier+0.68*x);
	color += vec3(0.89,0.58,0.18)*rim*(0.11+0.48*edge)*(1.0-0.7*y);
	ALBEDO = color;
}
