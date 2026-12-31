// The two clocks advance continuously. Changing wind changes the advection
// speed, without jumping to another part of the noise field.
uniform vec3 clock; // time, signed wind distance, extent of the mirage
uniform vec3 activity; // thermal lift, crosswind, solar glow
uniform sampler2D turbulence : repeat_enable, filter_linear;
uniform int front_count;
uniform vec4 fronts[3]; // origin, age, strength, failure

vec4 cells(vec2 p) {
	vec2 f = fract(p);
	return textureLod(turbulence, (floor(p) + f*f*(3.0 - 2.0*f) + 0.5) / 128.0, 0.0);
}

float fog(vec2 p) {
	vec4 layers = vec4(cells(p).r, cells(p*2.07).g, cells(p*4.31).b, cells(p*8.55).a);
	return dot(layers, vec4(0.51, 0.27, 0.145, 0.075));
}

float bell(float x) {
	return exp(-x*x);
}

// A compression followed by a rarefaction. The lens expands more rapidly
// along the horizon, where the temperature gradient is steepest.
vec3 pressure(vec2 p, float wobble) {
	vec3 crest = vec3(0.0);
	for (int i = 0; i < front_count; i++) {
		vec4 wave = fronts[i];
		vec2 q = (p - vec2(wave.x, 0.01)) * vec2(1.0, 2.1);
		float t = wave.y;
		float d = length(q) - 1.06*t*(1.42 - 0.42*t) + wobble*0.029;
		float fade = wave.z * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.22, 1.0, t));
		float light = 0.39*bell(d*106.0) + 0.30*bell(d*23.0) + 0.22*bell((d + 0.029)*186.0);
		light *= 0.45 + 0.85*smoothstep(-0.39, 0.44, wobble);
		float lens = bell(d*33.0) - 0.68*bell((d + 0.048)*32.0);
		crest += vec3(lens, light, light*wave.w) * fade;
	}
	return crest;
}

// Large convective cells carry smaller eddies up through the image. The
// high-frequency component dies away above the hot boundary layer.
vec3 convection(vec2 p) {
	vec2 slow = vec2(clock.y*0.47, clock.x*0.32);
	vec2 large = cells(p*vec2(8.0, 5.3) - slow).rg - 0.5;
	vec2 q = p + large*0.049;
	vec2 medium = cells(q*vec2(29.0, 21.0) - slow*2.4).gb - 0.5;
	q += medium*0.011;
	vec2 fine = cells(q*vec2(93.0, 72.0) - slow*5.5).ra - 0.5;
	vec2 shimmer = cells(q*vec2(55.0, 292.0) - slow*8.8).ba - 0.5;
	float hot = exp(-abs(p.y)*11.0);
	float scale = (0.0007 + 0.0075*hot) * (0.82 + 1.44*activity.x);
	vec2 bend = large*0.84 + medium*0.81 + fine*0.52 + shimmer*hot*0.83;
	return vec3(bend*scale, large.x + medium.x*0.54 + fine.x*0.27);
}

// Near grazing incidence two rays can reach the viewer, one upright and
// one turned back by the hot layer. The lower branch compresses in depth.
vec2 optical_path(vec2 p, vec2 bend, float front) {
	p += bend;
	p.y += front * 0.011;
	p.x += front * 0.005;
	if (p.y < 0.0) {
		float depth = -p.y;
		vec2 gust = vec2(clock.y, clock.x);
		vec2 pocket = cells(p*vec2(11.0, 57.0) + gust*vec2(-0.65, 0.42)).rg - 0.5;
		vec2 bands = cells(p*vec2(26.0, 266.0) + gust*vec2(-1.65, 1.06)).ba - 0.5;
		vec2 fine = cells(p*vec2(51.0, 752.0) + gust*vec2(-2.6, 3.7)).rg - 0.5;
		vec2 ripple = pocket + bands*0.58 + fine*0.52;
		p.y = depth*(1.16 + depth*3.4 - 0.35*activity.x);
		p += ripple * vec2(0.026, 0.042) * smoothstep(0.0, 0.12, depth);
	}
	return p;
}

// Sunlit grains drift downwind and lift off the dunes at different depths.
float dust(vec2 p, vec2 velocity, float density, float pixel) {
	vec2 grid = (p - velocity*clock.yx)*density;
	vec4 seed = cells(floor(grid) + 7.0);
	vec2 local = fract(grid) - 0.5 - (seed.xy - 0.5)*0.68;
	float phase = seed.z*54.0 + clock.x*(0.6 + seed.w);
	local.y -= 0.095*sin(phase);
	float d = length(local*vec2(0.87,1.0)) / density;
	float size = 0.00044 + 0.00093*seed.w;
	float grain = 1.0 - smoothstep(max(size - pixel,0.0), size + pixel, d);
	float lift = 0.56 + 0.44*cos(phase*2.3);
	return (grain + 0.28*bell(d*196.0))*lift*smoothstep(0.55,1.0,seed.z);
}
