shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Cortex.gdshaderinc"

varying vec3 ink;
varying float focus;

vec3 fibre(vec3 a,vec3 b,float u,vec4 root,vec4 f) {
	float m = clock.y;
	float phase = 6.31*u+root.y*8.6+0.57*m;
	float wave = sin(u*PI);
	float w = 0.28+length(a-b)*0.11;
	float lane = f.z-0.5;
	vec2 bend = radial(root.w*TAU+u*2.16)*(0.79+0.36*sin(phase*1.7));
	bend += vec2(lane+0.16*sin(phase+lane*5.0),0.83*lane*cos(phase+lane*2.0));
	vec3 p = mix(a,b,u) + wave*w*vec3(bend,0.35*cos(phase)+0.44*lane);
	p.xy += wave*(0.19*sin(2.1*phase)+0.12*cos(3.7*phase+lane))*radial(phase+9.0*f.x);
	return p;
}

void vertex() {
	int id = INSTANCE_ID;
	vec4 f = rand4(id+692);
	float u = UV.x;
	float side = UV.y*2.0-1.0;
	vec3 p;
	vec3 next;
	vec3 color;
	float gain;
	float w;
	float t = clock.y;
	if (id < 42*84) {
		int i = id/84;
		int limb = (id%84)/6;
		vec3 cell = nucleus(i);
		p = cell + dendrite(i,limb,f,u);
		next = cell + dendrite(i,limb,f,u+0.004);
		float wave = 0.5+0.5*sin(9.0*u-t*3.71+f.y*1.28+float(limb));
		float fire = pow(wave,14.0);
		float energy = spark_time(i);
		color = mix(nerve_color(i),WHITE,0.18+0.44*fire*(1.0-u));
		gain = (0.24+1.3*fire)*(0.24+0.88*energy)*(0.68+0.92*f.z)*pow(1.0-u,1.2);
		w = (0.024+0.051*square(1.0-u)+0.019*fire)*(0.39+0.66*f.x);
	} else {
		int k = id - 42*84;
		int bundle = k/16;
		int i = bundle/5;
		int head = i/14;
		int j = min(i+1+(bundle%5)*2+(i+head)%3,41);
		vec4 root = rand4(bundle+934);
		float weight = sqrt(influence(i,j,head));
		vec3 a = nucleus(i);
		vec3 b = nucleus(j);
		p = fibre(a,b,u,root,f);
		next = fibre(a,b,u+0.003,root,f);
		float phase = fract(t*(0.28+0.16*root.x)-root.z+0.069*f.z);
		float pulse = gauss((u-phase)*26.0);
		float peak = gauss((u-phase)*111.0);
		color = mix(nerve_color(i),nerve_color(j),u);
		color = mix(color,head_tint(head),0.27+0.22*weight);
		color = mix(color,WHITE,0.56*pulse);
		gain = (0.061+0.14*f.y+0.37*pulse+0.75*peak)*(0.39+1.66*weight);
		gain *= smoothstep(0.0,0.24,min(u,1.0-u))+0.42;
		w = (0.012+0.022*weight+0.021*pulse)*(0.52+0.7*f.w);
	}
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float pixel = max(0.001,depth/optics.x);
	float blur = (1.0-smoothstep(1.25,7.35,depth)) + 0.3*smoothstep(20.0,62.0,depth);
	gain *= lens_gate(depth,50.0)*(1.0-0.59*smoothstep(17.0,42.0,depth))*min(1.0,w/pixel+0.13)/(1.0+4.9*blur);
	ink = color*gain;
	focus = 2.73-0.87*blur;
	float span = max(1.02*pixel,w)*(1.0+4.6*blur);
	VERTEX = ribbon(p,next,side,span,VIEW_MATRIX,INV_VIEW_MATRIX);
}

void fragment() {
	ALBEDO = ink*gauss((UV.y*2.0-1.0)*focus);
	ALPHA = 1.0;
}
