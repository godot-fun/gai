shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
#include "Watercourse.gdshaderinc"

varying flat float opacity;
varying flat float seed;
varying flat float mist;
varying flat vec3 tint;

void vertex() {
	float id = float(INSTANCE_ID);
	seed = hash(vec2(0.83,id));
	float shift = hash(vec2(id,3.14));
	float channel = mix(-0.159,0.147,hash(vec2(id,5.2)));
	vec2 lip = brink(channel);
	float stream = smoothstep(0.0,0.026,water_depth(lip));
	float spread = hash(vec2(id,8.87))-0.5;
	mist = step(id,79.5);
	float t = fract(shift+current()*(0.87+seed*0.34));
	float size = 0.002+seed*0.004;
	vec2 extent = vec2(1.0,1.7);
	vec3 center;
	tint = vec3(0.84,0.97,1.0);
	if (id<80.0) {
		// Slower recirculation lifts cold mist up the front of the spray.
		center = streamline(lip,channel,1.0);
		center.xz += from_survey(vec2(spread*0.34*t,0.024+0.063*t));
		center.y += t*(0.076+0.107*seed) - 0.013*sin(shift*TAU+4.7*t);
		size = 0.059+0.134*t;
		extent = vec2(1.25,1.05-0.28*t);
		tint = mix(vec3(0.72,0.95,1.0),vec3(0.81,0.85,0.96),t);
		opacity = 0.13*sin(PI*t);
	} else if (id<320.0) {
		// Ballistic spray clears the surface, then falls back into the bank.
		t = fract(shift+current()*(1.4+0.78*seed));
		center = streamline(lip,channel,0.98);
		center.xz += from_survey(vec2(0.34*t*spread,0.018+t*(0.035+0.071*seed)));
		center.y += 4.0*t*(1.0-t)*(0.037+0.099*seed);
		size *= 0.87;
		extent.y = 1.0+0.7*abs(1.0-2.0*t);
		opacity = sin(PI*t);
	} else {
		center = streamline(lip,channel,1.04*t);
		center.xz += from_survey(vec2(spread*0.086*t*t,t*(0.01+0.055*seed)));
		opacity = 0.82*sin(PI*t);
	}
	opacity *= stream;
	VERTEX = center + INV_VIEW_MATRIX[0].xyz*(UV.x-0.5)*size*extent.x;
	VERTEX += INV_VIEW_MATRIX[1].xyz*(UV.y-0.5)*size*extent.y;
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float soft = max(0.0,1.0-dot(p,p));
	float billow = grain(4.1*UV+vec2(seed*23.0,-elapsed*0.36));
	ALBEDO = tint;
	ALPHA = opacity*soft*mix(1.0,soft*billow,mist);
}
