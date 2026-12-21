// Local tangent coordinates are shared with the Red Spot in the wide shot.
// phase, encounter time, intensity and the route's offset in the cloud field.
uniform vec4 tempest;

vec2 storm_turn(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c)) * v;
}

// Wind shear winds the large eddies into filaments. Advect the density,
// cloud tops and their shadows through the same field to keep them attached.
vec3 cyclone(vec2 q, vec3 deck) {
	float t = tempest.y;
	vec2 jet = storm_turn(q, -0.21 * t);
	float eddy = texture(convection, jet * 0.49 + vec2(tempest.w, 0.02 * t)).r;
	float crest = texture(convection, jet * 1.22 + eddy * 0.17).r;
	// Break up the outer wall where it meets the surrounding jets.
	float radius = length(q);
	q += vec2(eddy - 0.5, crest - 0.5) * (0.035 + 0.085 * smoothstep(0.14, 1.0, radius));
	float r = length(q);
	float omega = 0.17 + 0.56 / (0.75 + 1.62 * r * r);
	float twist = (t - 6.0) * omega + 3.84 * r + tempest.w;
	vec2 flow = storm_turn(q, -twist);
	float broad = texture(convection, flow * 0.196 + 0.025 * t).r;
	vec2 curl = storm_turn(flow, 0.68 * (broad - 0.5));
	float billow = texture(convection, curl * 0.63 + vec2(-0.019 * t, 0.21 * broad)).r;
	vec2 ribbon = storm_turn(curl, 0.41 * (billow - 0.5));
	float filaments = texture(convection, ribbon * 1.35 + billow * 0.27).r;
	float cells = texture(convection, ribbon * 3.26 + 0.17 * filaments).r;
	float foam = texture(convection, jet * 7.4 + vec2(0.23 * cells, 0.16 * billow)).r;
	float top = texture(convection, jet * 3.8 + 0.21 * foam).r;
	float density = 0.42 * broad + 0.28 * billow + 0.21 * filaments + 0.18 * cells + 0.14 * foam - 0.10;
	float edge = r + (broad - 0.5) * 0.20 + (filaments - 0.5) * 0.13 + (foam - 0.5) * 0.036;
	float band = sin(14.0 * edge + 3.4 * billow + 2.8 * broad + 0.8 * cells);
	float swirl = sin(3.1 * curl.x + 3.5 * ribbon.y + band * 0.37);
	float height = smoothstep(0.25, 0.84, density + 0.088 * band + 0.077 * swirl + 0.29 * (top - 0.5));
	vec3 rust = mix(vec3(0.37, 0.088, 0.058), vec3(1.14, 0.49, 0.18), height);
	vec3 pearl = mix(vec3(0.44, 0.25, 0.20), vec3(1.21, 1.05, 0.89), height);
	float inner = 0.69 * smoothstep(0.32, 1.07, edge + 0.34 * (density - 0.51));
	float spiral = smoothstep(0.43, 0.91, swirl * 0.43 + density + 0.22 * (edge - 0.62));
	vec3 gas = mix(rust, pearl, clamp(inner + spiral * 0.51, 0.0, 1.0));
	float collar = exp(-abs(edge - 0.92 - 0.10 * swirl) * 9.3);
	gas += vec3(1.0, 0.94, 0.83) * collar * (0.13 + 0.50 * height);
	gas *= 0.78 + 0.32 * cells + 0.18 * foam + 0.12 * sin(43.0 * edge + billow * 4.1);
	// Sunlit tops at the inner wall fade into the much deeper, warm core.
	float wall = exp(-abs(edge - 0.228) * 17.4);
	gas += vec3(1.0, 0.61, 0.37) * wall * (0.25 + height * 0.61);
	gas = mix(gas, vec3(0.35, 0.082, 0.045) * (0.21 + 0.64 * density + 0.86 * top), 1.0 - smoothstep(0.035, 0.219, edge));
	gas *= 0.86 + 0.27 * top;
	float mix_in = tempest.z * (1.0 - smoothstep(1.02, 1.49, edge));
	return mix(deck, gas, mix_in);
}

float discharge(vec2 p, float seed) {
	float y = p.y;
	float zig = textureLod(convection, vec2(y * 0.63, seed), 0.0).r - 0.5;
	zig += 0.36 * (textureLod(convection, vec2(y * 2.2, seed), 0.0).r - 0.5);
	zig += 0.18 * (textureLod(convection, vec2(y * 9.9, seed), 0.0).r - 0.5);
	float x = p.x - zig * 0.17;
	float leader = exp(-abs(x) * 240.0) * (1.0 - smoothstep(0.15, 0.28, abs(y)));
	float branch = exp(-abs(x + 0.38 * y + 0.23 * y * zig) * 317.0);
	branch *= smoothstep(0.0, 0.018, y) * (1.0 - smoothstep(0.052, 0.19, y));
	return leader + branch * 0.76;
}

// Short double strokes light only a pocket of the surrounding cloud deck.
vec3 storm_light(vec2 q) {
	float clock = (tempest.x - 0.307 + 0.009 * tempest.w) * (10.9 + 0.48 * sin(tempest.w));
	float stroke = floor(clock);
	float age = fract(clock);
	float flash = smoothstep(0.0, 0.041, age) * exp(-8.9 * age);
	flash += 0.56 * exp(-abs(age - 0.173 + 0.062 * sin(stroke + tempest.w)) * 32.0);
	flash *= 0.85 + 0.32 * cos(stroke * 2.2 + tempest.w);
	if (stroke < 0.0 || stroke > 4.0 || flash < 0.007) {
		return vec3(0.0);
	}
	float angle = 2.38 * stroke + 0.56 * tempest.w;
	vec2 p = storm_turn(q, angle) - vec2(0.57 + 0.18 * cos(stroke * 3.75), 0.0);
	float dist = length(p);
	float cloud = texture(convection, q * 1.7 + stroke).r;
	float pulse = (0.34 + 1.46 * cloud) * exp(-dist * dist * 18.0);
	pulse += 1.08 * exp(-abs(p.x) * 24.0 - abs(p.y) * 3.8);
	float bolt = discharge(p, 0.28 * stroke + tempest.w);
	return (vec3(0.51, 0.77, 1.69) * pulse + vec3(3.12, 3.25, 4.0) * bolt) * (tempest.z * flash);
}
