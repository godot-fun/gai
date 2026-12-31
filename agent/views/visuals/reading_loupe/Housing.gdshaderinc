// Two rectangular luminaires and a warm bounce over the brushed titanium.
// Evaluate against the face normal: their reflections shift as the case tilts.
vec3 reflection(vec2 normal) {
	vec2 n = normalize(normal + tilt * 1.6);
	float key = dot(n, CROSS_LIGHT);
	float side = dot(n, vec2(0.418, 0.908));
	vec3 metal = vec3(0.115, 0.136, 0.161) + SILVER * (0.12 + 0.09 * n.x - 0.065 * n.y);
	metal += SILVER * (0.60 * strip(key, 0.36) + 0.47 * strip(key + 0.18, 0.05));
	metal += vec3(0.52, 0.67, 0.88) * (0.67 * strip(side, 0.16) + 0.53 * strip(side - 0.11, 0.023));
	metal += GOLD * 0.51 * strip(n.x + 0.02, 0.16);
	return light_theme ? metal * 0.68 + vec3(0.34, 0.355, 0.37) : metal;
}

// Side wall between the two projected rims. A groove passes all the way
// around the cylinder. The ridges are milled axially, not printed on its face.
vec3 barrel(vec2 n, float depth, float aa) {
	float phi = atan(n.x, -n.y);
	float detail = 1.0 - smoothstep(0.004, 0.009, aa);
	float knurl = 0.48 + 0.36 * sin(phi * 320.0 - 1.8 * depth) * detail;
	float crown = 0.24 + 0.28 * strip(depth - 0.23, 0.11) + 0.18 * strip(depth - 0.81, 0.06);
	vec3 alloy = light_theme ? vec3(0.26, 0.28, 0.30) : vec3(0.038, 0.044, 0.058);
	vec3 color = alloy + reflection(n) * crown * knurl;
	color *= 1.0 - 0.57 * strip(depth - 0.64, 0.083);
	return color * (1.0 - 0.61 * depth);
}

// The top witness and bottom scale plate remain stationary. The graduated
// track turns independently inside them and docks at the witness on focus.
vec3 housing(vec2 n, float r, float aa, float gleam, vec2 frag_coord) {
	float t = (r - GLASS) / (1.0 - GLASS);
	float feather = aa / (1.0 - GLASS);
	float theta = atan(n.x, -n.y);
	float turn = theta - dial_turn;
	vec3 metal = reflection(n);
	vec3 black = vec3(0.017, 0.024, 0.034);
	vec3 base = light_theme ? vec3(0.55, 0.586, 0.62) : black;
	vec3 face = base + metal * (light_theme ? 0.36 : 0.165);
	float grain = fract(52.982 * fract(dot(frag_coord, vec2(0.06711, 0.00584))));
	face += (grain - 0.5) * 0.036 + cos(58.0 * t) * (light_theme ? 0.014 : 0.006);
	float pitch = TAU / 120.0;
	float notch = floor(turn / pitch + 0.5);
	float major = 1.0 - step(0.5, mod(notch, 5.0));
	float index_line = 1.0 - step(0.5, mod(notch, 15.0));
	float dx = abs(turn - notch * pitch);
	float ink = 1.0 - smoothstep(0.0009 + major * 0.001, max(aa * 1.55, 0.0038) + major * 0.002, dx);
	ink *= band(t, 0.354, 0.505 + 0.132 * major + 0.085 * index_line, feather);
	float signal = strip(dot(n, vec2(cos(phase), sin(phase))) - 1.0, 0.12);
	float legibility = (0.57 + major * 0.31 + 0.10 * index_line) * (1.0 - 0.22 * resting);
	vec3 etch = light_theme ? black : SILVER;
	etch = mix(etch, accent.rgb, (0.33 * activity + 0.55 * tool_light) * signal);
	face = mix(face, etch, ink * legibility);
	float plate = PI - abs(theta);
	float fascia = scale_opacity * (1.0 - smoothstep(0.128, 0.142, plate));
	face = mix(face, light_theme ? vec3(0.91, 0.93, 0.96) : black * 1.5, fascia);
	float pin = length(vec2(11.0 * (plate - 0.117), t - 0.50));
	vec3 enamel = light_theme ? accent.rgb * 0.62 : mix(accent.rgb, SILVER, 0.12);
	face = mix(face, enamel, strip(pin, 0.084) * scale_opacity);
	float datum = 1.0 - smoothstep(-feather, feather, 17.0 * abs(theta) - (t - 0.38));
	face = mix(face, enamel, datum);
	vec3 color = mix(black, face, band(t, mix(0.28, 0.17, fascia), 0.79, feather));
	color += metal * (strip(t - 0.035, 0.040) + 0.79 * strip(t - 0.21, 0.035) * (1.0 - fascia));
	float level = 0.22 + 0.28 * activity + 0.30 * pulse + gleam + 0.31 * tool_light * signal;
	color += (0.06 + 0.18 * metal + accent.rgb * level) * strip(t - 0.123, 0.042);
	// Three reflections travel together while a tool is working.
	if (tool_light > 0.0) {
		float motor = mod(theta - phase - 0.5 * PI + PI, TAU) - PI;
		float traces = strip(motor, 0.093) + 0.78 * strip(motor + 0.24, 0.069) + 0.59 * strip(motor + 0.42, 0.045);
		color += tool_light * (0.46 * SILVER + 0.81 * accent.rgb) * traces * strip(t - 0.13, 0.087);
	}
	color += metal * (0.58 * strip(t - 0.80, 0.027) + strip(t - 0.898, 0.052));
	float knurl = 0.5 + 0.5 * sin(theta * 320.0 + t * 2.0) * (1.0 - smoothstep(0.004, 0.009, aa));
	color += (0.21 + knurl * 0.43) * metal * band(t, 0.93, 0.99, feather);
	return color;
}
