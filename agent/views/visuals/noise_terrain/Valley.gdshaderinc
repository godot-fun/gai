#include "Grain.gdshaderinc"
#include "Survey.gdshaderinc"
uniform sampler2D relief : filter_linear, repeat_disable;
uniform float span = 1.0;
uniform float elapsed;
uniform float flow;
uniform vec4 activity; // reasoning, response, tool, signed result

// Low ground holds water only on the sheltered side of the river lip.
const float BASIN_SHELTER = 0.76;

// Round just the spillway. The forest, river and cataract all use this map.
vec2 landform(vec2 xz) {
	vec2 p = survey(xz);
	float edge = max(xz.x,xz.y);
	float broken = grain(vec2(p.x*12.0,9.2)) + 0.42*grain(vec2(p.x*47.0,1.7));
	float outlet = 1.0-smoothstep(0.20,0.58,abs(p.x));
	p.y += outlet*((broken-0.71)*0.061*smoothstep(0.67,1.0,edge)-0.219*smoothstep(0.96,1.4142,p.y));
	p.x *= span;
	return from_survey(p);
}

float unpack_height(vec2 rg) {
	return dot(rg, vec2(1.6, 1.6/255.0)) - 0.35;
}

float elevation(vec2 xz) {
	return unpack_height(textureLod(relief,survey_uv(xz),0.0).rg);
}

float lift(vec2 p) {
	return 1.0 + 0.040*sin(2.8*p.x + flow) + 0.027*sin(4.6*p.y-flow*0.72)
		+ 0.060*activity.x + 0.019*activity.z;
}

// Let the summits move more than the foothills.
vec2 drift(vec2 xz, float h) {
	vec2 travel = sin(xz.yx*4.8 + vec2(flow,-flow)*1.17);
	return travel * max(h,0.0)*(0.062+0.024*activity.x)*max(vec2(0.0),1.0-xz*xz);
}
