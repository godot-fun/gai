// Additional carriers for the same 24,000 grains. The order is structural:
// wave crests, pleats, facets, jets and flock size all depend on it.
vec3 breakers(float h, float phase, float twist, float n) {
	float lane = floor(phase * (18.0 + n * 1.7));
	float z = lane / (17.0 + n * 1.7) - 0.5;
	float x = (h - 0.5) * 1.66;
	float front = x * n * 1.19 + z * 3.51 - 2.73 * twist;
	float wave = sin(front);
	float lift = 0.11 * sin(2.13 * front + 6.47 * z) + 0.119 * wave;
	x += 0.084 * cos(front);
	vec3 p = vec3(x, lift + 0.146 * sin(4.7 * z + twist), z * 0.87);
	p.yz = turn(0.36 + 0.46 * sin(1.67 * twist)) * p.yz;
	p.xy = turn(0.331 * twist) * p.xy;
	return p;
}

vec3 braid(float h, float phase, float twist, float n) {
	float angle = h * TAU;
	float ribbon = 0.176 * (floor(phase * 24.0) / 11.5 - 1.0);
	float tilt = 0.5 * (1.0 + 2.0 * mod(n, 3.0)) * angle + twist * 1.68;
	float radius = 0.316 + ribbon * cos(tilt);
	vec3 p = vec3(radius * axis(angle), ribbon * sin(tilt));
	p.yz = turn(0.66 + 0.41 * sin(twist * 1.19)) * p.yz;
	p.xz = turn(0.31 * twist) * p.xz;
	p.xy = turn(0.38 * twist - 0.31) * p.xy;
	return p;
}

vec3 jewel_cut(float h, float phase, float twist, float n) {
	float vertex = floor(phase * n);
	float select = fract(phase * n);
	float angle = TAU * vertex / n + twist * 1.34;
	float u = fract(h * 2.0);
	vec3 apex = vec3(0.0, 0.414, 0.0);
	vec3 waist = vec3(0.359 * cos(angle), -0.096, 0.359 * sin(angle));
	vec3 crown = vec3(0.213 * cos(angle), -0.289, 0.213 * sin(angle));
	float next = angle + TAU / n;
	vec3 neighbor = vec3(0.359 * cos(next), -0.096, 0.359 * sin(next));
	vec3 top = vec3(0.213 * cos(next), -0.289, 0.213 * sin(next));
	vec3 p;
	if (select < 0.246) { p = mix(waist, apex, u); }
	else if (select < 0.47) { p = mix(waist, neighbor, u); }
	else if (select < 0.68) { p = mix(crown, waist, u); }
	else if (select < 0.83) { p = mix(crown, neighbor, u); }
	else { p = mix(crown, top, u); }
	p.yz = turn(-0.171 - 0.48 * twist) * p.yz;
	p.xy = turn(-0.247 + 0.617 * twist) * p.xy;
	return p;
}

vec3 paper_fan(float h, float phase, float twist, float n) {
	float a = TAU * h;
	float pleat = abs(fract(h * n * 3.0) * 2.0 - 1.0);
	float len = 0.346 + 0.067 * sin(n * a + twist) + 0.044 * pleat;
	float r = len * sqrt(phase);
	if (phase > 0.743) { r = len * (0.941 + 0.059 * fract(phase * 3.89)); }
	float height = 0.18 * sin(n * a + twist) * phase + 0.136 * pleat * phase;
	vec3 p = vec3(r * axis(a), height);
	p.yz = turn(0.54 + 0.49 * twist) * p.yz;
	p.xy = turn(0.71 * twist) * p.xy;
	return p;
}

vec3 springs(float h, float phase, float twist, float n) {
	float jet = floor(h * n);
	float u = fract(fract(h * n) + 0.19 * twist);
	float angle = jet * TAU / n + 0.61 * twist;
	float spread = 0.34 + 0.21 * phase;
	float r = 0.031 + spread * u;
	float y = 0.23 - 0.57 * sin(PI * u) * (0.68 + 0.31 * phase) + 0.07 * u;
	float roll = TAU * phase * 7.0 + u * 11.31;
	vec3 p = vec3(r * cos(angle), y, r * sin(angle));
	p += vec3(0.024 * axis(roll), 0.019 * sin(roll)) * u;
	p.yz = turn(0.19 + 0.36 * cos(twist)) * p.yz;
	return p;
}

vec3 stellar_heart(float h, float phase, float twist, float n) {
	float a = TAU * h;
	float x = 16.0 * sin(a) * sin(a) * sin(a);
	float y = -13.0 * cos(a) + 5.0 * cos(2.0 * a) + 2.0 * cos(3.0 * a) + cos(4.0 * a);
	float ripple = phase * TAU + a * n + twist * 3.7;
	vec2 outline = vec2(x, y - 1.81) * (0.021 + 0.004 * sin(ripple));
	vec3 p = vec3(outline, 0.079 * cos(ripple));
	p.xz = turn(twist * 0.511) * p.xz;
	return p;
}

// The body is a spar between two articulated triangular wings, with two
// folded tails. Because wing and breast share a keel there are no gaps.
vec3 glider(float h, float phase, float twist, float n) {
	float index = alternate ? floor(h * min(7.0, n)) : 0.0;
	float u = alternate ? fract(h * min(7.0, n)) : h;
	float side = sign(phase - 0.5);
	float edge = abs(2.0 * phase - 1.0);
	float flap = 0.36 + 0.84 * sin(twist * 3.54 + 1.27 * index);
	float d = fract(edge * 13.1);
	if (edge < 0.61) { d = step(0.296, edge); }
	vec3 wing = vec3(0.166, -0.539 * cos(flap) * side, 0.539 * sin(flap));
	vec3 nose = vec3(0.469, 0.0, 0.0);
	vec3 keel = vec3(-0.296, 0.0, -0.116);
	vec3 fold = vec3(-0.139, -0.19 * side, 0.071);
	vec3 tail = vec3(-0.491, -0.127 * side, 0.017);
	vec3 p;
	if (edge < 0.41) { p = mix(mix(nose, keel, d), wing, u); }
	else if (edge < 0.671) { p = mix(mix(nose, tail, d), fold, u); }
	else if (edge < 0.83) { p = mix(mix(tail, fold, d), keel, u); }
	else { p = mix(nose, keel, u); }
	p.yz = turn(0.67 + 0.24 * cos(twist)) * p.yz;
	p.xy = turn(-0.24 + 0.17 * sin(twist)) * p.xy;
	if (alternate) {
		p *= index == 0.0 ? 0.59 : 0.191;
		float a = (index - 1.0) * TAU / (min(7.0, n) - 1.0) + twist * 0.74;
		if (index > 0.0) { p.xy += vec2(0.546, 0.326) * axis(a); }
	}
	return p;
}

vec2 chord(float h, float phase, float twist) {
	float n = path_order();
	vec3 p;
	if (gesture == WAVE) {
		p = alternate ? braid(h, phase, twist, n) : breakers(h, phase, twist, n);
	} else if (gesture == FOLD) {
		p = alternate ? paper_fan(h, phase, twist, n) : jewel_cut(h, phase, twist, n + 2.0);
	} else if (gesture == CASCADE) {
		p = alternate ? stellar_heart(h, phase, twist, n) : springs(h, phase, twist, n);
	} else {
		p = glider(h, phase, twist, n);
	}
	p.xy = turn(-0.5 * PI * portrait_amount()) * p.xy;
	return p.xy / (1.0 - 0.41 * p.z);
}
