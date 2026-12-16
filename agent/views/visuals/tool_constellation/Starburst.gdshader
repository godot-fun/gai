shader_type canvas_item;
render_mode unshaded;

// One short-lived optical pass above the sphere. No screen reads or exposure changes.
uniform float phase;
uniform float intensity;
uniform vec4 tint : source_color;
uniform vec4 pearl : source_color;
uniform vec2 stretch;
uniform bool rim_glint;

float hash(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	return fract(p*(p+p));
}

void fragment() {
	vec2 p = (UV*2.0-1.0)*stretch;
	float r = length(p);
	vec2 n = p / max(0.0001,r);
	float a = atan(n.y,n.x);
	float age = 1.0-phase;
	float radius = 0.035+0.88*(1.0-age*age);
	float d = (r-radius);
	float pixel = max(fwidth(r),0.0003);
	float azimuth = (a+3.141593)*25.46479;
	float seed = hash(floor(azimuth));
	float ray = pow(max(0.0,1.0-2.0*abs(fract(azimuth)-0.5)),7.0);
	float shafts = ray * seed*seed * exp(-5.0*r) * smoothstep(0.0,0.12,r);
	float shock = exp(-abs(d)/(0.002 + pixel*1.6)) + 0.24*exp(-abs(d)*38.0);
	shock *= (0.46+0.19*sin(a*9.0+phase*3.0)+0.3*sin(a*4.0-phase*4.0))*age;
	float flare = exp(-abs(p.y)*440.0 - abs(p.x)*3.8);
	flare += 0.55*exp(-abs(p.x)*520.0-abs(p.y)*12.0);
	flare += 0.24*exp(-abs(p.y)*51.0-abs(p.x)*2.0);
	float center = 1.45*exp(-r*11.0)+0.38*exp(-r*4.8);
	float light = (center + flare + shafts*1.9)*age*age + shock;
	if (rim_glint) {
		light = (center+2.1*flare+3.2*shafts)*0.88;
		light += exp(-abs(r-0.065)*112.0)*0.13;
	}
	vec3 rgb = mix(tint.rgb,pearl.rgb,smoothstep(0.16,0.88,light));
	float mask = 1.0-smoothstep(0.84,1.0,max(abs(UV.x*2.0-1.0),abs(UV.y*2.0-1.0)));
	COLOR = vec4(rgb,clamp(light*intensity,0.0,1.0)*mask*COLOR.a);
}
