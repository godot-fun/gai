shader_type canvas_item;
render_mode unshaded;

#include "Grain.gdshaderinc"

uniform sampler2D landscape : filter_linear, repeat_disable;
uniform sampler2D desktop : hint_screen_texture, repeat_disable, filter_linear;
uniform bool light_theme;
uniform vec2 frame;
uniform float span;
uniform float elapsed;
uniform float flow;
uniform vec4 activity;

// Premultiplied over, matching the antialiased viewport silhouette.
vec4 over(vec4 top,vec4 bottom) {
	return top + bottom*(1.0-top.a);
}

// Stagger the wing beats with gliding intervals as the flock crosses the valley.
float swift(vec2 p,float wing,float phase,float aa) {
	float x = abs(p.x)/wing;
	float beat = 0.33*sin(elapsed*6.5+phase)*smoothstep(-0.2,0.6,sin(elapsed*1.3+phase));
	float arc = (0.68+beat)*x - 0.59*x*x;
	float d = abs(p.y + wing*arc + p.x*0.14);
	float width = wing*(0.11-0.095*x);
	return (1.0-smoothstep(width-aa*0.56,width+aa*0.56,d))*(1.0-smoothstep(0.88,1.0,x));
}

float flock(vec2 p,float aa) {
	vec2 q = p-vec2(0.75-mod(elapsed*0.13+0.73,1.62),-0.115+0.064*sin(elapsed*0.94));
	float mask = 0.0;
	if (abs(q.x)<0.29 && abs(q.y)<0.15) {
		mask = swift(q,0.036,0.0,aa);
		mask += swift(q-vec2(0.096,-0.043),0.028,1.3,aa);
		mask += swift(q-vec2(0.144,0.029),0.034,4.6,aa);
		mask += swift(q-vec2(0.227,-0.08),0.021,2.7,aa);
		mask += swift(q-vec2(0.244,0.062),0.019,3.3,aa);
	}
	return min(mask,1.0)*(1.0-smoothstep(0.30,0.51,length(p)));
}

vec4 motes(vec2 p,float aa) {
	vec2 uv = (p + vec2(-flow*0.049,elapsed*0.021))*8.0;
	vec2 cell = floor(uv);
	float seed = hash(cell);
	vec2 point = fract(uv)-0.25-0.5*vec2(seed,hash(cell+6.7));
	point.x += 0.096*sin(elapsed*0.67+seed*74.1);
	float d = length(point)*0.125;
	float flicker = 0.54+0.45*sin(elapsed*(1.0+seed)+seed*99.0);
	float dust = (1.0-smoothstep(0.001,0.001+aa,d)) + 0.28*exp(-d*142.0);
	float edge = 1.0-smoothstep(0.67,1.0,length((p+vec2(0.0,0.22))*vec2(0.66,1.15)));
	edge *= 1.0-smoothstep(0.44,0.495,max(abs(p.x/frame.x),abs(p.y/frame.y)));
	float alpha = min(1.0,dust*edge*flicker*smoothstep(0.52-0.25*activity.y,0.86,seed));
	vec3 gold = light_theme ? vec3(0.86,0.42,0.11) : vec3(1.0,0.82,0.44);
	return vec4(gold,1.0)*alpha;
}

// Keep chat strokes readable even under a snow cap. The four offset taps
// soften the transition over the antialiased edges of text and icons.
float ink(vec2 uv) {
	vec4 sample_color = textureLod(desktop,uv,0.0);
	float y = dot(sample_color.rgb,vec3(0.2126,0.7152,0.0722));
	return sample_color.a*smoothstep(0.19,0.54,light_theme ? 1.0-y : y);
}

float clearance(vec2 uv,vec2 pixel) {
	vec2 d = pixel*1.5;
	vec2 e = vec2(d.x,-d.y);
	vec4 nearby = vec4(ink(uv+d),ink(uv-d),ink(uv+e),ink(uv-e));
	float edge = max(max(nearby.x,nearby.y),max(nearby.z,nearby.w));
	float halo = min(0.80,0.43*edge + 0.24*dot(nearby,vec4(1.0)));
	return 1.0-0.96*max(ink(uv),halo);
}

void fragment() {
	vec2 p = (UV - 0.5) * frame;
	float aa = fwidth(p.x);
	vec2 pass_uv = p-vec2(0.315*span,-0.42);
	// Resolve the subpixel treeline and narrow snow ridges in screen space.
	vec2 d = fwidth(UV)*0.25;
	vec2 e = vec2(d.x,-d.y);
	vec4 scene = (texture(landscape,UV+d)+texture(landscape,UV-d)
		+texture(landscape,UV+e)+texture(landscape,UV-e))*0.25;
	float glow = exp(-dot(pass_uv,pass_uv)*5.2);
	scene.rgb += vec3(0.18,0.075,0.024)*glow*scene.a;
	vec4 composite = over(vec4(0.05,0.08,0.135,1.0)*flock(pass_uv,aa),scene);
	composite = over(motes(p,aa),composite);
	if (composite.a < 0.001) {
		COLOR = vec4(0.0);
	} else {
		COLOR = vec4(composite.rgb/composite.a,composite.a*0.92*COLOR.a*clearance(SCREEN_UV,SCREEN_PIXEL_SIZE));
	}
}
