uniform sampler2D city : repeat_disable, filter_linear;
uniform vec4 accent : source_color;
uniform bool light_theme;

const vec2 SUN = vec2(-0.081, 0.147);
const float RADIUS = 0.146;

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

vec3 sunlight(vec2 p, float pixel, float glow) {
	vec2 s = p - SUN - vec2(0.037*sin(clock.x*0.087), -0.017*sin(clock.x*0.15));
	float r = length(s);
	float z = max(0.0, p.y);
	float lateral = bell(s.x*1.75);
	vec3 upper = light_theme ? vec3(0.72,0.82,0.89) : vec3(0.015,0.048,0.118);
	upper += accent.rgb * 0.033;
	vec3 dusk = light_theme ? vec3(0.96,0.81,0.77) : vec3(0.216,0.183,0.325);
	vec3 horizon = light_theme ? vec3(1.0,0.73,0.47) : vec3(0.97,0.292,0.071);
	vec3 sky = mix(upper, dusk, bell(z*2.97));
	sky = mix(sky, horizon, bell(z*5.62) * (0.61 + 0.39*lateral));
	sky += vec3(1.0,0.385,0.077) * (0.39 + 0.09*glow) * bell(r*3.82);
	sky += vec3(0.285,0.46,0.27)*lateral*bell(z*9.8);
	sky += vec3(0.58,0.26,0.089) * exp(-abs(r - RADIUS)*39.0);

	vec2 sunward = s / max(r, 0.0001);
	float beam = cells(sunward*14.0 + clock.x*0.046).x*0.74 + 0.26*cells(sunward*48.0).y;
	sky += vec3(1.0,0.72,0.48) * beam*0.15*bell((r - RADIUS)*6.5);

	// Broken streaks of dust alternately obscure and catch the low sun.
	vec2 wind = vec2(clock.y*0.009, clock.x*0.001);
	vec2 layer = p - wind;
	layer.y -= 0.062*sqrt(s.x*s.x + 0.13) - 0.015*bell(s.x*3.2);
	float billows = fog(layer * vec2(3.9, 16.0) + vec2(13.3, 2.1));
	float wisps = fog(layer * vec2(6.9, 71.0) + billows*0.87);
	float veil = smoothstep(0.39, 0.81, billows*0.54 + wisps*0.46);
	veil *= 0.12 + 0.88*bell((z - 0.235)*6.5);
	sky += (vec3(0.68,0.213,0.042)*lateral + vec3(0.23,0.068,0.057)) * veil;
	sky += vec3(0.41,0.143,0.068) * bell((billows*0.56 + wisps*0.44 - 0.63)*25.0) * veil;
	vec3 disc = mix(vec3(1.0,0.47,0.095), vec3(1.0,1.0,0.825), smoothstep(0.0,0.235,z));
	if (light_theme) {
		disc = mix(vec3(1.0,0.27,0.065), vec3(1.0,0.68,0.23), smoothstep(0.0,0.26,z));
	}
	float sun = 1.0 - smoothstep(RADIUS - pixel, RADIUS + pixel, r);
	disc += vec3(0.13,0.091,0.047)*exp(-abs(r-RADIUS)*310.0);
	sky = mix(sky, disc, sun);
	float filaments = fog(layer*vec2(11.0, 218.0) + 4.7);
	float streak = smoothstep(0.58, 0.77, 0.63*filaments + wisps*0.37);
	sky = mix(sky, vec3(1.0,0.45,0.15), sun*(veil*0.36 + streak*0.68));
	return mix(min(sky, vec3(1.0)), vec3(0.086,0.048,0.088), flock(p,pixel)*0.94);
}

float ridge(float x, float seed) {
	vec2 p = vec2(x*4.8, seed);
	return 0.51*cells(p).r + 0.26*cells(p*3.2).g + 0.14*cells(p*7.3).b
		+ 0.065*cells(p*18.7).a + 0.025*cells(p*53.0).b;
}

vec3 skyline(vec3 sky, vec2 p, float pixel, float glow) {
	float flank = smoothstep(0.15, 0.83, abs(p.x + 0.06));
	float z = p.y;
	float haze = exp(-abs(z)*28.0);
	// Integrate the small windows across the refracted pixel footprint.
	vec2 texel = min(fwidth(p), vec2(0.005))*vec2(0.25/1.792, 0.25/0.32);
	if (z < 0.23) {
		float far_h = (0.036 + 0.209*flank) * ridge(p.x, 51.8);
		float near_h = (0.014 + 0.153*flank) * ridge(p.x*1.53, 73.5);
		vec3 stone = light_theme ? vec3(0.46,0.305,0.38) : vec3(0.053,0.086,0.195);
		sky = mix(sky, stone, (1.0 - smoothstep(far_h - pixel, far_h + pixel, z))*0.37);
		sky = mix(sky, stone, (1.0 - smoothstep(near_h - pixel, near_h + pixel, z))*0.46);
	}
	if (abs(p.x) < 0.76 && z < 0.32) {
		vec2 uv = vec2(0.5 + p.x/1.792, 1.0 - z/0.32);
		vec4 plate = 0.25*(textureLod(city, uv + texel, 0.0) + textureLod(city, uv - texel, 0.0)
			+ textureLod(city, uv + vec2(texel.x, -texel.y), 0.0) + textureLod(city, uv - vec2(texel.x, -texel.y), 0.0));
		float depth = clamp(plate.r/max(0.001, plate.a), 0.0, 1.0);
		vec3 umbra = light_theme ? vec3(0.20,0.15,0.25) : vec3(0.015,0.025,0.090);
		umbra += accent.rgb*0.036;
		vec3 body = mix(sky, umbra, 0.26 + depth*0.76);
		float scatter = bell((p.x - SUN.x)*4.0);
		body += vec3(0.44,0.106,0.036)*scatter*(0.72 - depth*0.61);
		body += vec3(0.94,0.39,0.105)*plate.g*(0.29 + scatter*0.46);
		float lamp = 0.80 + 0.19*cos(clock.x*2.75 + p.x*178.0 + z*36.0) + 0.50*glow;
		body += vec3(1.0,0.61,0.18)*plate.b*lamp;
		sky = mix(sky, body, plate.a);
		// A second, near-horizontal path catches fragments of the lower
		// storeys in a narrow moving inversion above the salt.
		if (z < 0.11) {
			float layer = cells(vec2(p.x*9.1 + clock.y, z*89.0 - clock.x*0.55)).b;
			float fold = 0.031 + 0.018*activity.x + layer*0.016;
			float ghost = textureLod(city, vec2(uv.x, 1.0 - (fold*2.0 - z)/0.32), 0.0).r;
			sky += vec3(0.78,0.42,0.18)*(ghost - plate.r)*bell((z - fold)*62.0)*0.40;
		}
		vec2 glint = p - vec2(0.072,0.252);
		float flare = 0.68*bell(length(glint)*187.0) + 0.4*bell(length(glint*vec2(26.0, 895.0)));
		float flash = 0.16 + 0.72*pow(0.5 + 0.5*cos(clock.x*1.34 - 2.6), 8.0);
		sky += vec3(1.0,0.64,0.24)*flare*flash;
	}
	float glare = bell((p.x - SUN.x)*2.6);
	vec3 mist = mix(vec3(0.68,0.292,0.21), vec3(1.0,0.78,0.38), glare);
	return mix(sky, mist, (0.53 + glow*0.17)*haze);
}
