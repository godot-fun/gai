// Positive local Y is up and Z points towards the viewer. Canopy.gdshaderinc
// supplies the shared clock and the actual target of the final flight.
const float WING = 1.0;
const float TAIL = 2.0;
const float CREST = 3.0;

mat2 turn(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Shoulder leads, wrist and distal feathers follow. Sweeping the joints toward
// the viewer creates foreshortening on the power stroke, not just a flat hinge.
float beat(float t) {
	return -0.68 * (1.0 - smoothstep(0.60, 1.51, t))
			- 0.76 * (smoothstep(1.77, 2.34, t) - smoothstep(2.34, 2.97, t))
			- 0.62 * (smoothstep(2.93, 3.24, t) - smoothstep(3.24, 3.55, t));
}

vec3 bone(vec2 axis, float angle, float pitch) {
	vec3 v = vec3(turn(angle) * axis, 0.0);
	v.xz = turn(pitch) * v.xz;
	return v;
}

vec3 flex_wing(vec3 p, float side, float t) {
	vec3 rest = vec3(p.x * side, p.yz);
	float x = max(0.0, rest.x - 26.0);
	float arm = min(121.0, x);
	float forearm = clamp(x - 121.0, 0.0, 131.0);
	float hand = max(0.0, x - 252.0);
	float opening = 1.0 - smoothstep(0.64, 1.56, t);
	float a = beat(t) * 0.79;
	float b = beat(t - 0.093) * 1.11;
	float c = beat(t - 0.19 - 0.00019 * hand) * 1.26;
	float sweep = 0.14 + opening * 0.79 + 0.48 * sin(t * 4.58 - 2.0);
	float fold = 0.62 * opening;
	vec3 wing = vec3(26.0, 20.0, 0.0);
	wing += bone(vec2(arm, 0.62 * arm), a, 0.47 * sweep);
	wing += bone(vec2(forearm, 0.59 * forearm), b, sweep + fold);
	wing += bone(vec2(hand, 0.19 * hand), c, 0.77 * sweep - fold);
	vec3 chord = vec3(0.0, rest.y - (20.0 + 0.62 * arm + 0.59 * forearm + 0.19 * hand), rest.z);
	chord.yz = turn(0.28 * sin(t * 4.35 - x * 0.004 + side * 0.21)) * chord.yz;
	chord.xy = turn(mix(a, c, smoothstep(60.0, 410.0, x))) * chord.xy;
	wing += chord;
	wing.y += smoothstep(220.0, 650.0, x) * (9.0 * sin(8.4 * t - x * 0.013) + 6.0 * side);
	wing.x *= side;
	return mix(p, wing, smoothstep(21.0, 107.0, rest.x));
}

vec3 project_plume(vec2 vertex, vec4 traits, float t) {
	vec3 p = vec3(vertex, traits.y);
	float side = traits.z;
	float leave = smoothstep(2.32, 3.57, t);
	float spread = smoothstep(0.54, 1.57, t);
	float lag = 0.0;
	if (traits.x == WING) {
		p = flex_wing(p, side, t + side * 0.022);
	} else if (traits.x == TAIL) {
		float weight = smoothstep(0.0, 350.0, -p.y);
		float phase = t * 4.8 + p.y * 0.012 + traits.w * 1.1;
		p.x += weight * (55.0 * sin(phase) + 23.0 * cos(phase * 1.76));
		p.x *= mix(0.52, 1.0, spread);
		p.z += 42.0 * weight * sin(phase + p.x * 0.019);
		p.y += weight * (27.0 * sin(phase - 1.2) - 8.0 * cos(p.x * 0.037 + t * 6.5));
		lag = weight * 0.23;
	} else {
		float neck = smoothstep(32.0, 132.0, p.y);
		float angle = neck * (0.07 * sin(t * 4.0) + 0.22 * leave - 0.28 * (1.0 - spread));
		p.xy = vec2(0.0, 52.0) + turn(angle) * (p.xy - vec2(0.0, 52.0));
		if (traits.x == CREST) {
			p.y += smoothstep(0.0, 138.0, -p.x) * 24.0 * sin(6.5 * t + traits.w + p.x * 0.023);
		}
	}
	float transit = smoothstep(2.32, 3.57, t - lag);
	// Lean into the upstroke so the longest primaries sweep below the lunar inlays.
	float lift = smoothstep(1.35, 1.85, t) * (1.0 - smoothstep(1.85, 2.45, t));
	float bank = -0.055 + 0.079 * sin(t * 3.3 + 1.0) - 0.75 * transit - 0.045 * lift;
	p.xz = turn(0.095 * cos(t * 3.1) - 0.84 * transit) * p.xz;
	p.xy = turn(bank) * p.xy;
	float scale = (0.57 + 0.43 * spread - 0.037 * lift) * (0.026 + 0.974 * pow(1.0 - transit, 1.56));
	vec2 origin = vec2(-39.0 * spread, -221.0 - 177.0 * spread - 58.0 * smoothstep(1.87, 2.57, t));
	origin.x += 11.0 * sin(t * 3.1) - 8.0 * lift;
	vec2 center = mix(origin, MOON_CENTER, transit);
	center.y += 32.0 * sin(PI * transit);
	vec2 screen = center + p.xy * vec2(1.0, -1.0) * scale * (2200.0 / (2200.0 - p.z));
	return vec3(screen, p.z * scale);
}
