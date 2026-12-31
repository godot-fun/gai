// Each hook traces a curve in physical screen coordinates. Integrate
// the refraction here, after the scene transforms but before the UI.
uniform vec4 scrape; // strength, time since grip, warm/cool, contact
uniform vec4 grooves[12];

float sliver(float d, float width, float px) {
	return 1.0 - smoothstep(max(0.0, width - 0.55 * px), width + 0.72 * px, abs(d));
}

// Hairline fractures grow from the stationary point of first contact.
// One side of a sliver reflects the claw and the other sees the dark sky.
vec2 fissures(vec2 p, float finger, float px, vec3 silk, inout vec3 light, inout float shade) {
	float age = scrape.y + 0.042 - 0.009 * abs(finger - 1.36);
	if (age < 0.0 || dot(p, p) > 0.046) { return vec2(0.0); }
	float tension = smoothstep(0.0, 0.026, age) * (1.0 - smoothstep(0.121, 0.284, age));
	float impact = exp(-age * 15.7);
	vec2 displacement = vec2(0.0);
	for (int j = 0; j < 4; j++) {
		float id = finger * 17.1 + float(j) * 3.52;
		float seed = fract(0.618 * (id + 7.41));
		float theta = 1.571 * float(j) + 3.89 * finger + seed * 0.79;
		vec2 along = vec2(cos(theta), sin(theta));
		vec2 normal = vec2(-along.y, along.x);
		float extent = (0.054 + 0.119 * seed) * smoothstep(0.0, 0.034 + 0.044 * seed, age);
		float x = dot(p, along);
		if (x < 0.0 || x >= extent) { continue; }
		float k = mix(0.79, -0.67, seed);
		float u = x * (24.0 + 19.3 * fract(id * 1.31));
		float line = 0.28 * x * k + (abs(fract(u) - 0.5) - 0.5) * k * 0.023;
		float y = dot(p, normal) - line;
		float tip = 1.0 - smoothstep(0.018 * seed, extent + 0.012, x);
		float blade = tension * tip;
		float border = 0.00046 + 0.0029 * tip * max(0.0, 1.0 - abs(u - 0.73) * 1.42);
		float edge = sliver(y - border, 0.00047, px);
		float fold = sliver(y, border, px);
		float flare = exp(-abs(y) * 316.0) * (0.093 + 0.31 * impact);
		float fork = max(0.0, x - 0.022);
		float spur = sliver(y + (k + sign(k) * 0.31) * fork, 0.00033, px);
		spur *= smoothstep(0.021, 0.025, x) * (1.0 - smoothstep(0.028, 0.066, x));
		light += silk * blade * (0.79 * edge + 0.29 * spur + flare);
		shade = max(shade, (0.74 * fold + 0.17 * spur) * blade);
		displacement += normal * (0.011 * fold + 0.0032 * exp(-abs(y) * 147.0)) * blade;
	}
	float r = length(p);
	if (r < 0.026) {
		// The lip of a conchoidal chip catches the light on one side.
		float a = atan(p.y, p.x + 0.000001) + 5.03 * finger;
		float size = 0.0054 + 0.0014 * sin(5.0 * a) + 0.00084 * sin(9.0 * a + finger) + 0.0023 * cos(a);
		float lip = sliver(r - size, 0.00049, px) * smoothstep(-0.67, 0.64, sin(a + 0.143));
		float chip = sliver(r, size, px);
		float face = 0.5 + 0.5 * sin(4.0 * a + 0.84);
		shade = max(shade, tension * chip * face * 0.76);
		light += tension * silk * (0.73 * lip + chip * (1.0 - face) * 0.71 + 0.18 * exp(-89.0 * r));
	}
	return displacement;
}


// The input uses an isotropic coordinate frame fixed to the viewer.
// The returned offset bends the film on opposite sides of the cut.
vec2 score_glass(vec2 p, float px, out vec3 glint, out float shade) {
	glint = vec3(0.0);
	shade = 0.0;
	if (scrape.x < 0.001) { return vec2(0.0); }
	vec2 offset = vec2(0.0);
	vec3 heat = scrape.z > 0.0 ? vec3(1.0, 0.24, 0.019) : vec3(0.014, 0.62, 1.0);
	vec3 silk = scrape.z > 0.0 ? vec3(1.0, 0.83, 0.36) : vec3(0.51, 0.97, 1.0);
	vec3 white = vec3(1.0, 0.99, 0.924);
	for (int i = 0; i < 4; i++) {
		int k = 3 * i;
		vec2 tip = grooves[k + 2].zw;
		vec2 q = p - tip;
		float r = length(q);
		vec2 a = grooves[k].xy;
		if (r > 0.226 + length(a - tip)) { continue; }
		offset += fissures(p - a, float(i), px, silk, glint, shade);
		float d = 1.0;
		float sign_edge = 1.0;
		float arc = 0.0;
		vec2 normal = vec2(0.0);
		for (int j = 1; j < 6; j++) {
			vec4 pair = grooves[k + (j / 2)];
			vec2 b = ((j % 2) == 0) ? pair.xy : pair.zw;
			vec2 edge = b - a;
			float f = clamp(dot(edge, p - a) / max(1e-8, dot(edge, edge)), 0.0, 1.0);
			vec2 delta = p - mix(a, b, f);
			float length_here = length(delta);
			if (length_here < d) {
				normal = vec2(-edge.y, edge.x) / max(0.0003, length(edge));
				sign_edge = sign(dot(normal, delta));
				d = length_here;
				arc = (float(j - 1) + f) * 0.2;
			}
			a = b;
		}
		float pressure = scrape.w * exp(-r * 37.0);
		float impulse = smoothstep(0.002, 0.071, distance(grooves[k].xy, tip));
		float fade = smoothstep(0.0, 0.29, arc) * (1.0 - smoothstep(0.90, 1.13, arc)) * impulse;
		// Etch in fixed glass coordinates. A normalised arclength
		// would compress every nick into the first millimetre of the cut.
		float s = length(p - grooves[k].xy) + 0.137 * float(i);
		float nick = sin(141.0 * s) * cos(493.0 * s + 1.6) + 0.44 * sin(826.0 * s + 5.71);
		float width = (0.00173 + 0.00182 * arc + 0.00047 * nick) * fade;
		float razor = sliver(d - width, 0.00074, px) * fade;
		float bevel = exp(-abs(d - width) * 286.0) * fade;
		float ink = sliver(d, width, px) * fade;
		float splash = exp(-d * 77.0) * fade;
		offset += normal * sign_edge * (0.018 * bevel + 0.0057 * splash);
		offset += q * pressure * 0.57;
		shade = max(shade, 0.866 * ink + 0.129 * splash);
		// A dark facet and a very fine white bevel give the rip a hard edge.
		glint += silk * razor * (0.74 + sign_edge * 0.35) + heat * (0.3 * splash + 0.31 * bevel);
		if (r > 0.164) { continue; }
		float contact = scrape.w * (i < 3 ? 1.0 : 0.73);
		float streak = exp(-abs(q.x) * 19.0 - 421.0 * abs(q.y + 0.11 * q.x));
		float pin = exp(-r * 271.0);
		glint += (white * (2.67 * pin + 0.47 * streak) + heat * exp(-65.0 * r) * 0.92) * contact;
		// Tiny chips skid in a fan normal to each tooth. Their ballistic
		// time starts at first contact, independent of the rendering rate.
		for (int j = 0; j < 9; j++) {
			float id = float(i * 13 + j);
			float seed = fract(0.3173 + id * 0.61803);
			float u = clamp((scrape.y + 0.043 - seed * 0.096) * 6.83, 0.0, 1.0);
			float theta = 2.39996 * id;
			vec2 dir = vec2(cos(theta), sin(theta));
			float speed = 0.033 + 0.123 * fract(37.915 * seed);
			vec2 s = q - dir * u * speed + vec2(0.0, 0.044 * u - 0.063 * u * u);
			float y = dot(s, vec2(-dir.y, dir.x));
			float x = dot(s, dir);
			float needle = sliver(y, 0.00047 + 0.00071 * seed, px) * exp(-abs(x) * 242.0);
			glint += (white + silk) * sin(PI * u) * needle;
		}
	}
	shade *= scrape.x;
	glint *= scrape.x;
	return offset * scrape.x;
}
