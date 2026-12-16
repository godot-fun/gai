shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"

varying vec3 ink;
varying float sharp;

// Related strands sample adjacent traces on a fold. Short runs can pass
// across its grain and pick up a moving, anisotropic reflection.
vec3 trace(vec4 bundle, vec4 thread, float u, out vec3 color, out float join) {
	float s = thread.x*2.0-1.0;
	float g = bundle.w*2.0-1.0;
	float w = u - 0.5;
	float phase = bundle.x*TAU + 0.13*stamps.z + 1.64*w;
	float lean = 0.22*sin(phase*3.0 + bundle.w*5.0 + 0.58*stamps.x);
	float v = 0.03 + 0.94*bundle.y + 0.065*s + w*lean;
	float a = bundle.x*TAU + (0.78 + 1.64*bundle.z)*w - 0.067*max(0.0,stamps.z-11.0);
	a += 0.12*sin(5.0*v + phase) + 0.034*s;
	float depth = g*abs(g)*0.7 + 0.093*s + 0.027*cos(8.0*u + thread.z*3.8);
	join = mix(smoothstep(0.0,0.44,min(a, TAU-a)),1.0,choose());
	vec3 p = manifold(a,v,depth,0.72 + 0.27*bundle.z);
	color = pigment(a,v,depth,p.z);
	return project(p);
}

void vertex() {
	vec4 bundle = seed4(INSTANCE_ID/18 + 304);
	vec4 thread = seed4(INSTANCE_ID + 1301);
	float u = UV.x;
	float side = UV.y*2.0-1.0;
	vec3 color;
	vec3 dummy;
	float taper;
	float unused;
	vec3 p = trace(bundle,thread,u,color,taper);
	vec3 next = trace(bundle,thread,u+0.001,dummy,unused);
	float soft = smoothstep(0.0,1.0,abs(p.z-83.0)/320.0);
	float fade = sin(PI*u)*taper;
	float lit = 0.5 + 0.5*sin(11.0*u - 1.48*stamps.z + bundle.z*24.0 + thread.x);
	float fire = pow(lit,10.0);
	float spec = 0.27 + 0.78*pow(thread.w,3.0) + 0.3*fire;
	float width = 1.0 + 0.63*thread.y + 2.4*soft;
	sharp = 2.57 - 0.63*soft;
	float gain = (0.063 + 0.116*lit + 0.28*fire)*spec;
	if (thread.z < 0.21) {
		width *= 3.2;
		gain *= 0.16;
	}
	gain *= 1.39/(1.0 + 2.54*soft);
	gain *= 0.8 + 0.31*pulse.x + 0.37*pulse.y;
	gain *= (1.0-0.36*cycle.y)*clearance(p.xy)*fold()*(1.0-closing())*fade;
	ink = mix(color, PEARL, 0.37*fire)*gain;
	VERTEX = p.xy + normal_to(next.xy-p.xy)*side*max(width,1.03/px);
}

void fragment() {
	float d = (UV.y*2.0-1.0)*sharp;
	COLOR = vec4(ink*bell(d),1.0);
}
