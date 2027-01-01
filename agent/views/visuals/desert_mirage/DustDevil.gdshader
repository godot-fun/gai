shader_type canvas_item;
render_mode unshaded, blend_add;

// One instance per grain. A tool owns a group, with immutable seeds so
// retiring the oldest group never moves the grains in a surviving one.
#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"

uniform vec4 fronts[3]; // origin, age, strength, failed
uniform int grains_per_front;
uniform vec2 surface_size;
varying vec4 tint;
varying float mist;

vec4 seed_for(float id) {
	vec4 v = fract((id+0.85)*vec4(0.1031,0.1030,0.0973,0.1099));
	v += dot(v,v.wzxy + 33.33);
	return fract((v.xxyz + v.yzzw)*v.zywx);
}

// Particles spiral outwards as they rise, and curve sideways as they
// leave the column. Project the forward half slightly below the far half.
vec3 vortex(vec4 storm, vec4 seed, float age) {
	float height = age*(1.55 + 0.51*seed.g);
	float angle = storm.x*21.0 + 10.3*height + 4.7*storm.y;
	angle += 0.87*(seed.b - 0.5) + 3.1*step(0.766,seed.g);
	float scatter = seed.a - 0.5;
	float radius = 0.013 + 0.018*sin(4.9*height) + 0.141*height*height;
	radius *= (0.85 + 0.45*seed.r)*(0.52 + 0.62*storm.z);
	float curl = 0.039*sin(6.4*height - 2.1*storm.y);
	float center = storm.x + curl - height*(0.127*storm.y + 0.041);
	float x = center + radius*cos(angle) + scatter*height*height*0.133;
	float z = radius*sin(angle);
	float y = 0.006 + height*(0.182 + 0.126*storm.z) - z*0.174;
	y += (0.016 + 0.026*height)*scatter;
	return vec3(x,y,z);
}

void vertex() {
	int group = INSTANCE_ID/grains_per_front;
	int id = INSTANCE_ID - group*grains_per_front;
	vec4 storm = fronts[group];
	vec4 seed = seed_for(float(id));
	float age = storm.y - 0.476*seed.r;
	vec3 p = vortex(storm,seed,age);
	float phase = age*(1.55 + 0.51*seed.g);
	float life = smoothstep(0.0,0.067,phase)*(1.0 - smoothstep(0.46,0.995,phase));
	life *= 1.0 - smoothstep(0.776,1.0,storm.y);
	float front = smoothstep(-0.068,0.066,p.z);
	float flicker = 0.58 + 0.42*sin(17.2*seed.a + age*28.0);
	mist = step(0.827,seed.b);
	float radius = mix(0.00145 + 0.00262*seed.b,0.014 + 0.012*seed.g,mist);
	float pixels = max(1.18, radius*surface_size.y/sky_bounds.w)*(0.78 + 0.39*front);
	vec2 movement = vortex(storm,seed,age+0.003).xy - p.xy;
	vec2 axis = normalize(vec2(movement.x,-movement.y)+vec2(0.000001));
	vec2 local = UV*2.0-1.0;
	local.x *= 1.0 + min(1.68,length(movement)*419.0)*(1.0-mist);
	VERTEX = sky_uv(p.xy)*surface_size + pixels*(axis*local.x + vec2(-axis.y,axis.x)*local.y);
	vec3 hot = mix(vec3(1.0,0.368,0.046),vec3(1.0,0.953,0.52),seed.a);
	vec3 ember = mix(vec3(1.0,0.013,0.051),vec3(1.0,0.271,0.089),seed.a);
	float strength = mix(0.48 + 0.47*flicker,0.036,mist);
	tint = vec4(mix(hot,ember,storm.w), strength*life*storm.z*(0.38 + 0.62*front));
}

void fragment() {
	vec2 q = UV*2.0 - 1.0;
	float r = dot(q,q);
	float light = mix(0.29*exp(-5.7*r) + 1.17*exp(-24.0*r),exp(-4.4*r),mist);
	COLOR = vec4(tint.rgb, min(1.0,light*tint.a));
}
