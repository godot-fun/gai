shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Bake 64 periodic height slices once. A one-texel wrapped border keeps
// bilinear filtering inside each tile even as the wind crosses the seam.
vec3 seed(vec3 p, vec3 period) {
	vec3 q = fract(mod(p,period)*vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yxz+33.33);
	return fract((q.xxy+q.yxx)*q.zyx);
}

float swell(vec3 uv, vec3 period) {
	vec3 p = uv*period;
	vec3 cell = floor(p);
	vec3 f = smoothstep(vec3(0.0),vec3(1.0),fract(p));
	vec2 layers;
	for (int i=0; i<2; i++) {
		vec3 q = cell+vec3(0.0,0.0,float(i));
		float a = mix(seed(q,period).x,seed(q+vec3(1,0,0),period).x,f.x);
		float b = mix(seed(q+vec3(0,1,0),period).x,seed(q+vec3(1,1,0),period).x,f.x);
		layers[i] = mix(a,b,f.y);
	}
	return mix(layers.x,layers.y,f.z);
}

float billow(vec3 uv, vec3 period) {
	vec3 p = uv*period;
	vec3 cell = floor(p);
	float nearest = 1.0;
	for (int i=0; i<27; i++) {
		vec3 shift = vec3(float(i%3),float((i/3)%3),float(i/9))-1.0;
		vec3 v = shift+0.10+0.80*seed(cell+shift,period)-fract(p);
		nearest = min(nearest,dot(v,v));
	}
	return 1.0-sqrt(nearest);
}

void fragment() {
	vec2 pixel = UV*1024.0;
	vec2 tile = floor(pixel/128.0);
	vec2 xz = (mod(pixel,128.0)-1.0)/126.0;
	vec3 p = vec3(xz,(tile.x+8.0*tile.y)/64.0);
	vec3 cells = vec3(8.0,8.0,4.0);
	float body = billow(p,cells);
	float curl = billow(p,cells*2.0);
	float ridge = swell(p,cells*4.0);
	float tuft = swell(p,cells*8.0);
	float weather = swell(p,cells*0.5);
	float mass = 0.48*body+0.27*curl+0.17*ridge+0.08*tuft;
	COLOR = vec4(mass,0.55*curl+0.30*ridge+0.15*tuft,weather,1.0);
}
