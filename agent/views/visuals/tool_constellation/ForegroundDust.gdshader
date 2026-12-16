shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

// Suspended grains are in front of the belts. Project their physical centers
// through Camera3D so a dolly sweeps them past the lens at different speeds.
uniform float clock;
uniform float kick;
uniform float visibility;
uniform vec4 cool : source_color;
uniform vec4 gold : source_color;
varying vec3 hue;
varying float blur;
varying float opacity;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float t = clock*(0.038+0.045*seed.y);
	vec3 center = vec3((seed.xy-0.5)*vec2(2.9,2.15),1.06+1.55*seed.z);
	center.xy += vec2(0.27*sin(t+seed.z*32.0),0.16*cos(t+seed.w*22.0));
	vec3 eye = (VIEW_MATRIX*vec4(center,1.0)).xyz;
	float depth = -eye.z;
	blur = (1.0-smoothstep(0.44,2.32,depth))*pow(seed.w,2.0);
	float radius = 0.0011+0.0023*seed.w+blur*0.011;
	vec4 ndc = PROJECTION_MATRIX*vec4(eye,1.0);
	vec2 d = ndc.xy/max(0.01,ndc.w);
	vec2 axis = d/max(0.0001,length(d));
	vec2 p = VERTEX.xy*radius*2.0;
	p.x *= 1.0+kick*1.8;
	eye.xy += mat2(axis,vec2(-axis.y,axis.x))*p;
	POSITION = PROJECTION_MATRIX*vec4(eye,1.0);
	hue = mix(cool.rgb,gold.rgb,step(0.6,seed.w));
	opacity = smoothstep(0.46,0.91,depth)*(1.0-smoothstep(2.26,2.72,depth));
	opacity *= visibility*smoothstep(0.3,0.95,length(d))*(0.24+0.38*seed.w);
	opacity *= 0.76+0.24*sin(clock*1.28+seed.z*38.0);
}

void fragment() {
	float r = length(UV*2.0-1.0);
	float airy = exp(-r*r*5.8);
	float pupil = (1.0-smoothstep(0.43,1.0,r))*(0.56+0.42*smoothstep(0.16,0.65,r));
	ALBEDO = hue;
	ALPHA = mix(airy,pupil,blur)*opacity*(1.0-0.55*blur);
}
