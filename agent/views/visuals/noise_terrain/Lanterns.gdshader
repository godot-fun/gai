shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
#include "Valley.gdshaderinc"

varying float flicker;
varying float warmth;

// A line of lanterns on the path from the lake to the temple. Scattered
// embers in the trees pick up the same wave of light when text arrives.
void vertex() {
	float id = float(INSTANCE_ID);
	vec2 seed = vec2(hash(vec2(id,0.7)), hash(vec2(0.4,id)));
	float t = id/19.0;
	bool trail = INSTANCE_ID < 20;
	vec2 p = vec2(0.26+0.10*t + 0.046*sin(t*9.0),0.700-0.091*t);
	if (!trail) {
		p = vec2(seed.x*2.0-1.0,seed.y*0.83+0.01);
	}
	vec2 xz = from_survey(p);
	float h = elevation(xz);
	if (h<0.008 || h>0.27 || max(abs(xz.x),abs(xz.y))>0.97) {
		VERTEX = vec3(0.0);
	} else {
		float pulse = sin(t*5.0-elapsed*2.8)*0.5+0.5;
		float wind = 0.5+0.5*cos(elapsed*(0.7+seed.x)+id*23.1);
		float radius = (trail ? 0.038 : 0.023) * (1.0+0.48*activity.y*pulse);
		float ground = h*lift(p);
		vec2 loc = landform(xz)+drift(xz,ground);
		VERTEX = vec3(loc.x,ground+(trail ? 0.017 : 0.032+0.07*wind),loc.y)
			+ INV_VIEW_MATRIX[0].xyz*radius*(UV.x-0.5)
			+ INV_VIEW_MATRIX[1].xyz*radius*(UV.y-0.5);
		flicker = (trail ? 0.86+0.13*wind : 0.76*wind*wind) + activity.y*0.39*pulse;
		warmth = seed.x;
	}
}

void fragment() {
	float r = length(UV-0.5);
	float aa = max(fwidth(UV.x)*0.7,0.035);
	float core = (1.0-smoothstep(0.0,0.05+aa,r))*min(1.0,0.07/aa);
	float glow = exp(-r*6.7)*(1.0-smoothstep(0.29,0.5,r));
	vec3 ember = mix(vec3(1.0,0.21,0.018),vec3(1.0,0.57,0.09),warmth);
	ALBEDO = mix(ember,vec3(1.0,0.91,0.47),core);
	ALPHA = min(1.0,(core+0.65*glow)*flicker);
}
