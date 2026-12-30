shader_type spatial;
render_mode unshaded, cull_back;

uniform float pitch;
uniform float phase;
uniform vec3 impact;
uniform sampler2D layout_map : filter_nearest, repeat_disable;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"

varying vec3 world_position;
varying vec3 local_position;
varying vec3 center;
varying vec3 surface_normal;
varying vec4 lens;

void vertex() {
	center = MODEL_MATRIX[3].xyz;
	world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	local_position = VERTEX/pitch;
	surface_normal = mat3(MODEL_MATRIX)*NORMAL;
	lens = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 n = normalize(surface_normal);
	vec3 v = normalize(CAMERA_POSITION_WORLD-world_position);
	vec3 r = reflect(-v,n);
	vec3 l = normalize(vec3(-0.72,1.25,-0.83));
	float nl = max(0.0,dot(n,l));
	float nv = max(0.0,dot(n,v));
	float rim = pow(1.0-nv,3.0);
	float height = smoothstep(-0.21,0.18,local_position.y);
	float occlusion = 0.0;
	float bounce = 0.0;
	ivec2 cell = ivec2(round(center.xz/pitch))+ivec2(9);
	vec2 direction = sign(local_position.xz);
	for (int j=0;j<2;j++) {
		vec2 axis = j==0 ? vec2(direction.x,0.0) : vec2(0.0,direction.y);
		ivec2 id = cell+ivec2(axis);
		if (min(id.x,id.y)>=0 && max(id.x,id.y)<=18) {
			vec4 near_stone = texelFetch(layout_map,id,0);
			float influence = max(0.0,dot(n.xz,axis))*max(0.0,near_stone.a)*exp(-near_stone.g*2.8);
			occlusion += influence*influence;
			bounce += influence*near_stone.r;
		}
	}
	// A broad sky, a narrow window and the gold horizon reflected in the lens.
	vec2 pane = (r.xz-vec2(-0.51,-0.32))*vec2(2.0,3.8);
	float window = exp(-dot(pane,pane))*smoothstep(0.0,0.4,r.y);
	float specular = pow(max(0.0,dot(r,normalize(vec3(-0.58,0.76,-0.31)))),80.0);
	float soft = pow(max(0.0,dot(r,normalize(vec3(-0.45,0.75,-0.45)))),4.0);
	float horizon = exp(-abs(r.y+0.36)*6.0);
	float edge = smoothstep(-0.82,0.2,r.x)*horizon;
	vec3 gold = vec3(1.0,0.74,0.37);
	vec3 sky = vec3(0.74,0.90,1.0);
	vec3 black = vec3(0.009,0.017,0.025)+vec3(0.045,0.069,0.097)*nl;
	black += sky*(0.26*soft + 0.34*window + 0.60*specular);
	black += gold*(0.37*edge+0.15*rim)+sky*rim*0.39;
	black += sky*bounce*0.18;
	black += vec3(0.10,0.32,0.35)*smoothstep(0.04,0.85,r.x)*max(0.0,r.y)*0.7;
	float angle = lens.b*2.9;
	vec2 grain = vec2(cos(angle),sin(angle));
	float band = dot(local_position.xz,grain)+0.48*local_position.y+0.018*silk(local_position.xz*8.0);
	float striation = cos(band*95.0)*0.018+cos(band*58.0)*0.014;
	vec3 white = mix(vec3(0.48,0.53,0.57),vec3(0.957,0.946,0.894),pow(nl,0.67));
	white += vec3(0.068,0.066,0.054)*height + gold*(0.12*edge+0.055*bounce);
	white += striation+sky*(0.16*window+0.33*specular)-0.13*rim;
	vec3 stone = mix(black,white,lens.r);
	stone *= (0.81+0.19*height)*(1.0-0.43*occlusion);
	float halo = exp(-length(center.xz-impact.xy)*36.0)*impact.z;
	stone += gold*halo*(0.10+0.48*rim);
	if (texelFetch(layout_map,cell,0).b > 0.0) {
		float swirl = 0.5+0.5*sin(phase*4.1+5.3*n.x-3.7*n.z);
		float crest = (0.34+0.66*swirl)*(1.0-smoothstep(0.0,0.71,nv));
		stone = mix(stone,gold*vec3(1.28,0.97,0.55),0.82*crest);
		stone += gold*(0.13+swirl*0.35)*(1.0-height*0.76);
	}
	if (lens.a>0.5) {
		float erosion = 0.64*silk(local_position.xz*14.0+lens.b)+0.36*(0.5+local_position.y*2.3);
		float cut = lens.g*1.32-erosion;
		if (cut<0.0) { discard; }
		stone = mix(stone,gold,1.0-smoothstep(0.0,0.16,cut));
	}
	ALBEDO = stone;
}
