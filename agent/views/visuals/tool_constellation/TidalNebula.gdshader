shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float spread;
uniform float pulse;
uniform float wave;
uniform float flare;
uniform float eclipse;
uniform vec2 impact_center;
uniform vec2 impact_scale;
uniform float impact_phase;
uniform bool daylight;
uniform vec4 azure : source_color;
uniform vec4 ice : source_color;
uniform vec4 ember : source_color;
uniform vec2 source;
uniform vec2 scale_xy;
uniform vec2 drift;

varying float visibility;

void vertex() {
	visibility = COLOR.a;
}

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
	// A spherical pulse refracts the cloud texture, never the UI behind it.
	vec2 radial = (UV-impact_center)*impact_scale;
	float range = length(radial);
	float front_age = impact_phase*(2.0-impact_phase);
	float band = (range-front_age)/(0.035+0.06*front_age);
	float shock = exp(-band*band)*(1.0-impact_phase)*smoothstep(0.0,0.13,impact_phase);
	vec2 uv = UV - radial/max(0.001,range)*0.024*shock/max(impact_scale,vec2(0.01));
	vec4 volume = texture(TEXTURE,clamp(uv,vec2(0.001),vec2(0.999)));
	vec2 screen = (uv-source)*scale_xy;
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
	a *= 0.91-0.45*eclipse;
	float fog = volume.a * (0.48+0.37*flare);
	vec3 scatter = volume.rgb/max(volume.a,0.003);
	float opacity = min(a,0.53)+fog*(1.0-min(a,0.53));
	rgb = (rgb*min(a,0.53)+scatter*fog*(1.0-min(a,0.53)))/max(opacity,0.001);
	rgb = mix(rgb,ember.rgb,0.35*shock);
	opacity = opacity*(daylight ? 0.49 : 1.0)+spark+0.095*shock*mask;
	// The rim is visible at grazing incidence, with a faint inner echo.
	float hoop = exp(-abs(range-front_age)*104.0);
	hoop += 0.38*exp(-abs(range-front_age*0.9)*126.0);
	hoop *= pow(1.0-impact_phase,2.0)*smoothstep(0.0,0.096,impact_phase);
	rgb = mix(rgb,mix(ember.rgb,ice.rgb,0.35),min(1.0,hoop*1.5));
	opacity += 0.58*hoop;
	float edge = min(min(UV.x,UV.y),min(1.0-UV.x,1.0-UV.y));
	COLOR = vec4(rgb,min(opacity,1.0)*smoothstep(0.0,0.07,edge)*visibility);
}
