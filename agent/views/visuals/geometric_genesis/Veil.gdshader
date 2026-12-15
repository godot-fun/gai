shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "Harmonics.gdshaderinc"

uniform float aperture;
uniform float opacity;
uniform float field;
uniform float release;

// A scalar field on the resolved silhouette. The iso-line is the hot
// cutting edge. Empty spaces between components stay transparent.
float cut_time(vec2 p) {
	float mode = cue.x;
	vec2 q = rotate_by(p,-cue.y);
	float r = length(q);
	float a = atan(q.y,q.x+1e-6);
	float k = cue.z;
	float t;
	if (mode == SHATTER) {
		t = r + 0.11*cos(k*a) + 0.051*cos(3.0*k*a+7.0*r);
	} else if (mode == SLIDE) {
		float row = floor((q.y+1.0)*0.5*k);
		t = 0.48 + 0.31*q.y + 0.176*q.x*(2.0*mod(row,2.0)-1.0);
	} else if (mode == CREASE) {
		t = 0.92 - abs(q.y) - 0.17*abs(q.x) + 0.061*cos(a*k);
	} else if (mode == UNFURL) {
		t = 0.92 - 0.88*r + 0.183*cos(k*a-2.57*r);
	} else if (mode == BRAID) {
		t = abs(q.y) + 0.16*cos(k*PI*q.x + 3.1*q.y);
	} else if (mode == TURBINE) {
		t = fract(2.0*a/TAU + 0.27*r + 0.031*cos(k*a));
	} else if (mode == WINGS) {
		t = 0.73 + 0.331*q.y - 0.72*abs(q.x);
	} else if (mode == RIPPLE) {
		t = 0.51 + 0.346*q.x + 0.198*sin(q.y*k+2.73*q.x);
	} else if (mode == EQUATOR) {
		t = 0.914 - 1.36*abs(q.y) + 0.11*cos(k*q.x);
	} else if (mode == ASCEND) {
		t = 0.53 + 0.44*q.x + 0.091*sin(2.94*k*q.y);
	} else if (mode == WHIRL) {
		t = 0.774 - 0.665*r + 0.171*sin(k*a + 11.9*r);
	} else {
		t = 0.73*abs(q.x) + 0.292*abs(q.y);
	}
	return 0.17 + 0.722*clamp(t,0.036,1.0);
}

void fragment() {
	vec4 raw = texture(TEXTURE, UV);
	vec2 p = (UV-0.5)*field;
	float iris = mix(1.0, smoothstep(0.312,0.376,length(p)),aperture);
	float light = max(raw.r,max(raw.g,raw.b));
	float coverage = night ? (0.78+0.21*light) : (0.86-0.12*light);
	if (sculpture.x == AURORA) {
		coverage *= smoothstep(0.023,0.347,light);
	}
	if (release > 0.0) {
		float cut = cut_time(p)-release;
		// Project to pixels so a shallow slope cannot wash out an entire face.
		float slope = clamp(length(vec2(dFdx(cut),dFdy(cut))),0.00042,0.013);
		float px = clamp(radius/350.0,0.87,1.87);
		float d = cut/(slope*px);
		float edge = 0.89*bell(d/2.4) + 0.31*bell(d/10.7);
		vec3 tint = mix(dye,pearl(),0.69);
		raw.rgb = mix(raw.rgb,tint*raw.a,min(1.0,edge));
		raw *= smoothstep(-3.49,0.0,d);
	}
	COLOR = raw * (coverage*iris*opacity);
}
