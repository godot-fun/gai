shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float spread;
uniform float pulse;
uniform float wave;
uniform float flare;
uniform bool daylight;
uniform vec4 azure : source_color;
uniform vec4 ice : source_color;
uniform vec4 ember : source_color;
uniform vec2 source;
uniform vec2 scale_xy;
uniform vec2 drift;

float mist(vec2 p) {
	mat2 octave = mat2(vec2(1.64,1.23),vec2(-1.23,1.64));
	float sum = 0.0;
	float gain = 0.52;
	for (int i = 0; i < 6; i++) {
		sum += gain * texture(grain, p).r;
		p = octave*p + 0.235;
		gain *= 0.52;
	}
	return sum;
}

void fragment() {
	// Differential rotation winds the diffuse cloud and the narrower filaments
	// at different rates. The outer falloff leaves the underlying app transparent.
	vec2 screen = (UV-source)*scale_xy;
	vec2 p = mat2(vec2(0.984,0.178),vec2(-0.178,0.984))*screen;
	p.y *= 1.64;
	float r = length(p);
	float angle = -1.68*log(0.19+r) + 0.05*clock + 0.018*pulse + 0.75;
	mat2 spin = mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)));
	vec2 q = spin * p;
	float t = clock*0.0014;
	vec2 low = vec2(mist(q*0.044+t), mist(p*0.06-t+0.33))-0.5;
	float veil = mist(q*0.102+low*0.046+drift);
	float thread = mist((p+low*0.14)*0.27-drift);
	float lane = abs(q.y + 0.43*low.x + 0.09*low.y);
	float ridge = exp(-lane*(4.2+5.0*r));
	float cloth = smoothstep(0.33,0.78,veil*0.68+thread*0.32);
	float filament = pow(max(0.0,1.0-abs(veil-0.525)*13.0),3.0);
	float mask = (1.0-smoothstep(0.66,1.33,r))*smoothstep(0.06,0.34,r);
	mask *= 1.0-smoothstep(spread*1.25,spread*1.25+0.31,r);
	float a = mask * (0.21+ridge)*(cloth*(0.56+0.34*thread)+0.085*filament);
	float front = exp(-abs(r-spread)*16.0);
	a *= (0.60+0.24*pulse+0.42*flare+front*0.68);
	vec3 violet = daylight ? vec3(0.31,0.22,0.64) : vec3(0.37,0.21,0.97);
	vec3 rgb = mix(violet,azure.rgb,smoothstep(-0.24,0.28,q.x+low.y));
	rgb = mix(rgb,ice.rgb,clamp(cloth*ridge*0.85+thread*0.16,0.0,1.0));
	rgb = mix(rgb,ember.rgb,smoothstep(0.15,0.42,low.x+low.y+front*0.24));
	// Resolve a few pinpoints inside the luminous dust lanes.
	vec2 stars = (screen+drift)*vec2(145.0,145.0);
	float seed = textureLod(grain,(floor(stars)+0.5)/128.0,0.0).r;
	float spark = step(0.86,seed)*exp(-dot(fract(stars)-0.5,fract(stars)-0.5)*134.0);
	spark *= (0.61+0.39*sin(clock*1.84+seed*142.0))*mask*(ridge+0.11);
	rgb = mix(rgb,ice.rgb,clamp(2.0*spark,0.0,1.0));
	float surge = exp(-abs(r-wave)*9.5)*mask;
	rgb = mix(rgb,ember.rgb,0.68*surge);
	a += 0.28*surge*cloth;
	float opacity = min(a,0.62)*(daylight ? 0.57 : 1.0)+spark;
	float edge = min(min(UV.x,UV.y),min(1.0-UV.x,1.0-UV.y));
	COLOR = vec4(rgb,min(opacity,1.0)*smoothstep(0.0,0.07,edge)*COLOR.a);
}
