shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// Carry altitude and the two components of its gradient together. Smooth
// only the joins between facets, keeping the main crests well defined.
vec3 join_ridges(vec3 a, vec3 b, float width) {
	float t = clamp(0.5 + 0.5*(a.x-b.x)/width,0.0,1.0);
	vec3 s = mix(b,a,t);
	s.x += width*t*(1.0-t);
	return s;
}

vec3 massif(vec2 p, vec2 centre, float height, vec2 pitch, vec2 slant) {
	vec2 d = p - centre;
	vec2 q = (d + slant * d.yx) * pitch;
	vec2 dist = sqrt(q*q + vec2(0.00071));
	vec2 slope = q / dist * pitch;
	vec3 a = vec3(dist.x,slope.x*vec2(1.0,slant.x));
	vec3 b = vec3(dist.y,slope.y*vec2(slant.y,1.0));
	vec3 r = 0.67*join_ridges(a,b,0.080) + 0.33*(a+b);
	r.x = min(1.6,r.x);
	return vec3(height - r.x * (1.0 - 0.225*r.x), r.yz*(0.45*r.x-1.0));
}

vec3 divides(vec2 p) {
	vec3 h = massif(p,vec2(0.176,0.32),0.887,vec2(3.49,3.32),vec2(0.34,-0.27));
	h = join_ridges(h,massif(p,vec2(0.086,0.34),0.731,vec2(3.3,3.1),vec2(-0.59,0.18)),0.084);
	h = join_ridges(h,massif(p,vec2(0.267,0.26),0.695,vec2(4.38,3.07),vec2(0.46,0.43)),0.084);
	h = join_ridges(h,massif(p,vec2(0.008,0.19),0.598,vec2(3.1,3.7),vec2(0.49,0.48)),0.084);
	h = join_ridges(h,massif(p,vec2(0.332,0.415),0.559,vec2(4.52,2.89),vec2(0.63,-0.46)),0.084);
	h = join_ridges(h,massif(p,vec2(0.964,0.303),0.761,vec2(3.42,3.4),vec2(0.34,-0.69)),0.084);
	h = join_ridges(h,massif(p,vec2(0.822,0.405),0.608,vec2(3.71,3.85),vec2(-0.44,-0.12)),0.084);
	h = join_ridges(h,massif(p,vec2(0.890,0.185),0.511,vec2(3.2,3.63),vec2(-0.67,0.43)),0.084);
	h = join_ridges(h,massif(p,vec2(0.765,0.39),0.465,vec2(3.17,3.21),vec2(-0.61,0.35)),0.084);
	h = join_ridges(h,massif(p,vec2(0.929,0.275),0.707,vec2(4.05,4.0),vec2(-0.42,-0.53)),0.051);
	h = join_ridges(h,massif(p,vec2(0.608,0.44),0.436,vec2(3.37,2.5),vec2(0.37,-0.47)),0.054);
	float distant = 0.309 + 0.066 * noise2(p * 18.0 + 12.9) - 1.93 * abs(p.y - 0.457);
	distant += 0.057 * noise2(p * 42.1) - 0.035;
	return join_ridges(h,vec3(distant,0.3,1.93),0.09);
}

// Blend short wave trains aligned to the local contours. Their phase gives
// a ridge height and a cross-slope gradient for the next, finer channels.
vec2 channels(vec2 p, vec2 across) {
	vec2 c = floor(p);
	vec2 u = fract(p);
	vec2 w = u*u*(3.0-2.0*u);
	vec2 wave = vec2(0.0);
	for (int i=0; i<4; i++) {
		vec2 corner = vec2(i%2, i/2);
		vec2 falloff = mix(1.0-w,w,corner);
		float phase = TAU * (dot(u-corner,across) + cell_seeds(c+corner).r);
		wave += vec2(cos(phase),sin(phase)) * falloff.x * falloff.y;
	}
	return wave * inversesqrt(dot(wave,wave)+0.105);
}

void fragment() {
	vec2 q = UV * vec2(1.0,RIDGE_DEPTH);
	vec2 shift = vec2(noise2(q*12.0+17.0),noise2(q*9.7-5.6))-0.5;
	shift += 0.29 * (vec2(noise2(q*37.0),noise2(q*42.0+5.4))-0.5);
	vec2 p = q + vec2(0.041,0.041)*shift;
	vec3 shape = divides(p);
	float base = shape.x + 0.068*(noise2(p*16.3)-0.5) + 0.021*(noise2(p*59.3)-0.5);
	vec2 grad = shape.yz;
	float rock = base;
	float freq = 17.0;
	float scale = 0.024;
	float cut = 0.0;
	for (int i=0; i<5; i++) {
		vec2 across = vec2(grad.y,-grad.x) * inversesqrt(dot(grad,grad)+1.84);
		vec2 wave = channels((p+0.017*shift)*freq,across);
		wave *= 0.49 + 0.65*dot(across,across);
		rock += scale * (wave.x + 0.27*wave.x*wave.x - 0.08);
		grad -= across * wave.y * (scale * freq * TAU) * 0.338;
		cut += wave.x * (scale * 15.0);
		freq *= 2.19;
		scale *= 0.446;
	}
	float grain = noise2(p*251.0) + 0.49*noise2(p*523.1);
	float height = mix(base,rock,smoothstep(0.01,0.44,base)) + 0.0078*(grain-0.74);
	height *= smoothstep(0.0,0.096,q.y);
	// Split elevation over RG so a single 8-bit step cannot form terraces.
	float scaled_height = clamp(height,0.0,1.0) * 255.0;
	COLOR = vec4(floor(scaled_height)/255.0,fract(scaled_height),0.5+cut*0.72,1.0);
}
