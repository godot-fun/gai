shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// Return a potential and its two partial derivatives. Periodic lattice
// gradients keep the current smooth across the tile boundaries.
vec3 potential(vec2 p, vec2 offset) {
	vec2 origin = floor(p);
	vec2 q = p-origin;
	vec2 u = q*q*q*(q*(q*6.0-15.0)+10.0);
	vec2 du = 30.0*q*q*(q-1.0)*(q-1.0);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 corner = vec2(i%2,i/2);
		vec2 g = cell_seeds(mod(origin+corner,7.0)+offset).rg-0.5;
		g *= inversesqrt(max(dot(g,g),0.000001));
		float projection = dot(q-corner,g);
		vec2 w = mix(1.0-u,u,corner);
		vec2 dw = (2.0*corner-1.0)*du;
		sum += vec3(projection,g)*w.x*w.y;
		sum.yz += projection*dw*w.yx;
	}
	return sum;
}

void fragment() {
	// Integer rotation and scale keep every octave periodic on the same tile.
	vec2 p = UV*7.0 + vec2(1.254,0.76);
	mat2 step_up = mat2(vec2(2.0,1.0),vec2(-1.0,2.0));
	vec3 eddy = potential(p,vec2(3.0,51.0));
	vec3 roll = potential(step_up*p,vec2(73.0,31.0));
	vec2 gradient = eddy.yz + 0.145*(roll.yz*step_up);
	// Turn the gradient by 90 degrees to get a divergence-free velocity.
	vec2 drift = vec2(gradient.y,-gradient.x);

	float thickness = 0.0;
	float shadow = 0.0;
	float weight = 0.62;
	vec2 up = vec2(0.0,1.0);
	for (int i=0; i<5; i++) {
		vec3 layer = potential(p,vec2(11.0+21.0*float(i),19.0));
		thickness += layer.x * weight;
		shadow -= dot(layer.yz,up)*weight;
		p = step_up*p+vec2(3.17,1.054);
		up = step_up*up*0.4472136;
		weight *= 0.625;
	}
	// R integrates density, G approximates lighting from above, BA carry velocity.
	COLOR = 0.5+vec4(thickness,shadow*0.34,drift*0.277);
}
