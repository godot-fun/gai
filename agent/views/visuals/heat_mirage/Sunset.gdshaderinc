// A loose flock glides across the disc. Separate wing beats, lift and bank
// keep the birds from moving like a single cutout.
float flock(vec2 p, float pixel) {
	float flight = 0.74 - mod(clock.x*0.041 + 0.82, 1.48);
	vec2 q = p - vec2(flight, 0.193 + 0.049*sin(3.75*flight));
	if (abs(q.x) > 0.18 || abs(q.y) > 0.117) {
		return 0.0;
	}
	float birds = 0.0;
	for (int i = 0; i < 10; i++) {
		float n = float(i);
		vec4 seed = cells(vec2(1.0 + n, 19.0));
		float phase = clock.x*(1.25 + 0.57*seed.y) + 27.0*seed.z;
		float x = (n - 4.5)*0.028 + seed.x*0.015;
		float y = 0.33*x + (seed.y - 0.5)*0.086;
		vec2 r = q - vec2(x + 0.008*sin(phase*0.35), y + 0.010*sin(phase));
		float span = 0.0045 + 0.007*seed.w;
		float u = abs(r.x) / span;
		if (u < 1.0) {
			float flap = sin(phase*6.0)*smoothstep(-0.32,0.75,sin(phase*0.88));
			float wing = u*(1.0 - u)*0.61 + u*(0.12 + flap*0.43);
			float d = abs(r.y - span*wing - r.x*0.28*sin(phase*0.79));
			float w = span*(0.088 + 0.051*bell(u*9.0))*(1.0 - u*u);
			birds = max(birds, (1.0 - smoothstep(w - pixel*0.62, w + pixel*0.62, d))*(1.0-u*u*u));
		}
	}
	return birds*(1.0 - smoothstep(0.47,0.71,abs(flight)));
}

uniform sampler2D stone : repeat_disable, filter_linear;

vec3 mountains(vec3 sky, vec2 p, float pixel) {
	if (p.y > 0.297) {
		return sky;
	}
	float x = p.x;
	if (abs(x) > 1.3) {
		x = sign(x)*(1.60 - 0.30/(1.0 + (abs(x) - 1.30)/0.30));
	}
	vec2 uv = vec2(0.5,0.0) + vec2(x,p.y)/vec2(3.2,0.30);
	vec2 d = pixel*0.28/vec2(3.2,0.30);
	vec4 cliff = 0.25*(textureLod(stone,uv+d,0.0) + textureLod(stone,uv-d,0.0)
		+ textureLod(stone,uv+vec2(-d.x,d.y),0.0) + textureLod(stone,uv+vec2(d.x,-d.y),0.0));
	vec3 rock = light_theme ? vec3(0.308,0.238,0.459) : vec3(0.031,0.052,0.165);
	vec3 bounce = light_theme ? vec3(0.362,0.234,0.259) : vec3(0.168,0.111,0.142);
	float veil = bell((p.y-0.063*cliff.x)*14.0);
	rock += cliff.b*bounce + vec3(0.274,0.083,0.033)*veil;
	rock += vec3(0.964,0.367,0.124)*cliff.g*(0.76 + 0.17*activity.z);
	float depth = clamp(cliff.r*0.97 + 0.13*veil,0.0,0.89);
	vec3 air = light_theme ? vec3(1.0,0.702,0.556) : vec3(0.827,0.292,0.175);
	air = mix(air,sky,0.43 + 0.29*veil);
	rock = mix(rock,air,depth*0.76);
	vec3 nocturne = mix(vec3(0.013,0.019,0.083),vec3(0.089,0.193,0.386),depth);
	nocturne += vec3(0.111,0.137,0.284)*cliff.b + vec3(0.173,0.473,0.62)*cliff.g;
	nocturne += vec3(0.04,0.185,0.35)*veil + (light_theme ? vec3(0.17,0.108,0.20) : vec3(0.0));
	return mix(sky,mix(rock,nocturne,night),cliff.a);
}
