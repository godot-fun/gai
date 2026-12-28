// Coordinates in the two rolls of birds during a flypast. Each primary has
// its own curved shaft. Pull a little mass towards it, then comb the trailing
// edge apart. No bird changes identity or jumps to the next feather.
float preen(inout float u, inout float s, float branch, float outer, float phase) {
	float side = sign(u - 0.5);
	float tip = abs(2.0 * u - 1.0);
	s *= 1.0 - outer * glide * 0.33;
	float chord = clamp(0.5 - 0.5 * s, 0.0, 1.0);
	float quill = tip * (16.7 - 2.83 * tip) - (1.23 + tip) * chord * chord + 0.15 * sin(9.2 * tip);
	float wave = TAU * quill + 0.21 * sin(17.0 * tip - motion.x * 4.0);
	float hand = smoothstep(0.08, 0.72, tip) * (1.0 - branch) * glide;
	float pull = hand * smoothstep(0.02, 0.92, chord);
	float barb = 0.5 + 0.5 * cos(wave);
	u -= side * 0.0059 * sin(wave) * pull;
	s -= (0.57 * barb * barb + 0.30 * barb - 0.24) * pull * pow(chord, 3.5) * smoothstep(0.02, 0.72, tip);
	// The outer two tail plumes flow further downstream than the central fan.
	float fork = branch * glide * (1.0 - smoothstep(0.08, 0.31, u));
	float streamer = smoothstep(0.42, 0.88, abs(s));
	u += (1.0 - streamer) * 0.117 * fork;
	s = mix(s, sign(s) * (0.77 + abs(s) * 0.224), fork * (0.41 + 0.59 * streamer));
	s += fork * (0.058 * sin(38.0 * u + 3.2 * motion.x) + 0.035 * sin(phase));
	return wave;
}

// Staggered rows of coverts, a narrow line of reflected light along the
// leading edges, and warmer, individually lit ends on the long primaries.
vec4 wing_light(float tip, float s, float shaft, float phase) {
	float t = motion.x;
	float chord = 0.5 - 0.5 * s;
	float gleam = 0.5 + 0.5 * cos(9.2 * tip - 2.96 * t + 1.2 * chord);
	float vane = 0.5 + 0.5 * cos(shaft + 0.16 * phase);
	float primary = smoothstep(0.09, 0.62, tip) * smoothstep(0.18, 0.67, chord);
	float flute = 0.5 + 0.5 * cos(133.0 * tip - 12.0 * chord + 0.42 * phase);
	float scallop = smoothstep(0.64, 1.0, 0.5 + 0.5 * cos(27.5 * chord + 2.9 * tip + 1.6 * flute));
	float glint = pow(vane, 7.0) * primary;
	float base = clamp(0.85 - 0.89 * chord + 0.27 * gleam - 0.32 * primary * (1.0 - vane), 0.0, 1.0);
	vec3 indigo = shadow_color.rgb * (ink ? 0.89 : 0.44);
	vec3 hue = mix(indigo, plume_color.rgb, smoothstep(0.03, 0.89, base));
	hue += shadow_color.rgb * (ink ? 0.03 : 0.31) * (1.0 - base) * (vane + 0.08);
	float silver = (1.0 - smoothstep(-0.02, 0.22, chord)) * 0.84 + 0.67 * glint;
	silver += (1.0 - primary) * (0.24 + 0.35 * gleam) * scallop;
	hue = mix(hue, pearl_color.rgb, clamp(silver, 0.0, 1.0));
	float gold = smoothstep(0.68, 0.978, tip) * (0.23 + 0.74 * vane);
	gold += 0.90 * smoothstep(0.96, 1.34, chord) + 0.62 * glint * pow(gleam, 2.0);
	gold += smoothstep(0.58, 0.84, 1.0 - tip) * 0.45 * scallop;
	hue = mix(hue, sun_color.rgb, min(1.0, gold));
	float gaps = smoothstep(0.52, 0.92, chord) * primary * (1.0 - smoothstep(0.00, 0.61, vane));
	float lift = smoothstep(0.44, 0.89, gleam) * (0.21 + 0.79 * glint);
	hue = mix(hue, vec3(1.0, 0.96, 0.77), ink ? 0.0 : lift * 0.62);
	return vec4(hue, (1.09 + 0.44 * glint) * (1.0 - 0.50 * gaps));
}

vec4 body_light(float u, float s, float phase) {
	float tail = 1.0 - smoothstep(0.29, 0.51, u);
	float centre = 1.0 - smoothstep(0.05, 0.92, abs(s));
	float line = 0.5 + 0.5 * cos(20.0 * s + 3.0 * u + phase * 0.32);
	float mantle = 0.5 + 0.5 * cos(86.0 * u - abs(s) * 3.52 + 0.84 * line + phase * 0.38);
	vec3 c = mix(shadow_color.rgb * 0.60, plume_color.rgb, 0.26 + 0.69 * centre + 0.05 * line);
	c = mix(c, pearl_color.rgb, centre * (0.31 + 0.69 * mantle));
	vec3 ocelli = mix(plume_color.rgb, pearl_color.rgb, pow(line, 2.0));
	ocelli = mix(ocelli, sun_color.rgb, smoothstep(0.78, 1.08, abs(s)) * (1.0 - smoothstep(0.10, 0.35, u)));
	c = mix(c, ocelli, tail);
	float throat = smoothstep(0.42, 0.82, u) * smoothstep(-0.52, 0.75, s);
	float crown = smoothstep(0.69, 0.87, u);
	float collar = smoothstep(0.49, 0.70, u) * (1.0 - smoothstep(0.71, 0.85, u));
	c = mix(c, sun_color.rgb, (0.63 + 0.37 * mantle) * max(throat, crown));
	c = mix(c, pearl_color.rgb, collar * (0.53 + 0.43 * mantle) * centre);
	c = mix(c, pearl_color.rgb, smoothstep(0.74, 0.91, u) * (1.0 - smoothstep(0.06, 0.77, abs(s + 0.21))));
	c = mix(c, sun_color.rgb, smoothstep(0.89, 0.966, u));
	// A small opening in the face. It is negative space within the flock.
	float eye = length(vec2((u - 0.872) * 15.3, s - 0.36));
	c = mix(c, pearl_color.rgb, 1.0 - smoothstep(0.24, 0.43, eye));
	return vec4(c, (1.15 + 0.31 * centre) * smoothstep(0.21, 0.30, eye));
}
