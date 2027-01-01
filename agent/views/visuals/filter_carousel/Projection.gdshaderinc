// A soft centre bounds angular motion where many sectors meet.
// Coordinates and the core radius are fractions of the shorter side.
vec2 radial_motion(vec2 q, float core, float radial, float twist) {
	return (q * radial + vec2(-q.y, q.x) * twist) * inversesqrt(dot(q, q) + core * core);
}

// Broad motion of the live print, in fractions of the available travel.
// Follow the long waves of the material. Fine grain, individual needles
// and discontinuous cell IDs would split a stroke into unrelated pieces.
vec2 screen_motion(int style, vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float span = min(size.x, size.y);

	// Photographic processes
	if (style == 1) {
		// Slide adjoining slats in opposite directions, parallel to the blinds.
		vec2 hinge;
		float tilt, yaw;
		float plane = blind_plane(uv, size, hinge, tilt, yaw);
		float slide = sin(PI * (plane - 0.19)) * (0.63 + 0.30 * tilt);
		return vec2(1.0, -0.46 - 0.068 * yaw) * slide + vec2(0.13 * yaw, 0.24 * tilt);
	} else if (style == 94) {
		// A wave of developer washes across the submerged plate.
		float bath = 1.17 * t + 7.8 * uv.y + 2.1 * uv.x;
		float wake = 0.69 * t - 8.0 * uv.x + 1.5 * sin(bath);
		return vec2(0.81 * sin(bath), 0.61 * cos(wake) + 0.23 * cos(bath));
	} else if (style == 57) {
		// The film bows out at the hot gate and curls back at the cooler edge.
		float heat = sin(1.08 * t + 2.1 * uv.y - 0.7) + 0.47 * sin(1.69 * t - 4.3 * uv.y);
		float gate = uv.x + 0.16 * uv.y + 0.084 * sin(4.5 * uv.y + 0.85 * t) - 0.86 + 0.11 * heat;
		float curl = exp(-12.0 * gate * gate);
		return vec2(0.54 * heat - 0.46 * sin(7.0 * gate), (0.38 + 0.65 * curl) * cos(8.0 * gate + t));
	}

	// Ink and pigment
	if (style == 31) {
		// Drag broad swaths of wet paint in the direction of the knife.
		float drift = value_noise(p / 207.0);
		float pass_phase = TAU * (0.248 * t - dot(p / 24.0, vec2(0.064, 0.029)));
		float drag = sin(pass_phase + 1.2 * drift);
		return turn(vec2(0.94 * drag, 0.33 * cos(0.73 * t + 4.7 * uv.x)), 2.2 * (drift - 0.5));
	} else if (style == 32) {
		// Wet pigment follows the broad absorbency of the sheet.
		vec2 q = p * 0.0043;
		vec2 phase = wash_phase(q, 0.32 + 0.36 * value_noise(q * 1.71));
		return 0.71 * vec2(cos(phase.x), sin(phase.y));
	} else if (style == 56) {
		// Two diagonal pencil passes push and release the paper across the grain.
		vec2 axis = turn(p, 0.76);
		float beat = 0.076 * sin(1.39 * t) + 0.057 * sin(2.07 * t);
		float red = sin(0.019 * axis.y - TAU * (0.331 * t + beat));
		float blue = sin(0.016 * axis.x + TAU * (0.288 * t - beat));
		return turn(vec2(0.78 * red, 0.53 * blue), -0.76);
	} else if (style == 95) {
		vec2 axis = turn(p, -0.36);
		vec2 pressure = engraving_pressure(axis, 0.68 * sin(axis * vec2(0.024, 0.032)));
		return turn(pressure * vec2(-0.56, 0.73), 0.36);
	}

	// Electronic signals
	if (style == 8) {
		vec2 q = 2.0 * uv - 1.0;
		vec2 curved;
		float deflection;
		float focus = tube_focus(q, curved, deflection);
		vec2 bow = q * (q.yx * q.yx - 0.44) * (1.0 - q * q);
		return 2.65 * bow + vec2(0.61 * focus, 0.43 * cos(0.91 * t - 5.3 * curved.x));
	} else if (style == 43) {
		// Row banks slide sideways as they recharge. Ease between addresses.
		float row = p.y / 18.0;
		float scan = 0.482 * t - 0.029 * row + 0.106 * sin(0.97 * t + row * 0.2);
		float bank = smoothstep(-0.79, 0.79, sin(TAU * scan));
		return vec2(1.52 * (bank - 0.5), 0.24 * sin(0.013 * p.x + 1.2 * t));
	} else if (style == 96) {
		// Follow the actual scope carrier between the discrete beam rows.
		vec2 trace = scope_signal(p.x, p.y / 15.0 - 0.5, 0.74 * t);
		float sweep = 0.32 * sin(0.008 * p.x + 0.78 * t);
		return vec2(0.44 * cos(0.014 * p.y + 0.84 * t), 0.63 * trace.x + sweep);
	} else if (style == 41) {
		// Sort neighbouring columns together so the five-pixel cuts stay in the ink.
		float col = p.x / 5.0;
		float drag = 1.38 * t + 0.073 * col - 0.0066 * p.y + 0.54 * cos(0.87 * t + 0.011 * p.y);
		float pull = smoothstep(-0.94, 0.94, sin(drag)) - 0.5;
		return vec2(0.27 * cos(1.96 * t - 0.041 * col), 1.71 * pull);
	}

	// Folded paper, rising towers and moving contour lines
	if (style == 76) {
		vec2 grid = vec2(p.x + 0.28 * p.y, p.y) / vec2(85.0, 64.0);
		vec2 wave = crease_phase(grid);
		vec2 pleat = abs(sin(wave)) - 0.5;
		return -0.65 * vec2(cos(wave.x), sin(wave.y)) + 0.59 * pleat.yx;
	} else if (style == 77) {
		vec2 grid = relief_origin(p);
		float ridge = 1.21 * t - 0.52 * grid.x + 0.31 * grid.y;
		float lift = smoothstep(-0.83, 0.83, sin(ridge + 0.71)) - 0.5;
		float sway = cos(0.92 * t + 0.68 * grid.y + 0.26 * grid.x);
		return vec2(0.39 * sway, 1.44 * lift + 0.27 * sway);
	} else if (style == 28) {
		vec2 q = (uv - 0.5) * size / span;
		float hinge;
		float focus = mirror_focus(length(q), hinge);
		float roll = 0.35 * sin(1.31 * t + 3.4 * length(q));
		return radial_motion(q, 0.16, 3.83 * focus, roll + 0.4 * hinge * sin(6.0 * azimuth(q)));
	} else if (style == 84) {
		vec2 q = (uv - 0.5) * size / span;
		float core = 0.14;
		float r = 0.5 * log(dot(q, q) + core * core);
		vec2 phase = spiral_phase(r, azimuth(q));
		return radial_motion(q, core, 0.65 * sin(phase.x), 0.86 * cos(phase.y));
	} else if (style == 65) {
		vec2 field = p * 0.0033;
		float lift = 2.66 * field.x + 1.69 * field.y + 2.8 * value_noise(field * 1.7) - 0.93 * t;
		float fault_line = 2.2 * field.y - 3.65 * field.x + 3.2 * value_noise(field * 1.6 + 14.0) + 0.78 * t;
		return 0.74 * vec2(cos(lift), sin(fault_line));
	}

	// Glass and water
	if (style == 97) {
		// Follow the long swell. Only highlights should collapse at a caustic.
		vec2 q = p / 22.0;
		float wave = dot(q, vec2(0.34, -0.26)) + 3.1 - 0.72 * t;
		float swell = sin(dot(q, vec2(0.21, 0.16)) - 0.83 * t);
		return vec2(0.80, -0.60) * (0.71 * sin(wave + 0.52 * swell)) + vec2(0.60, 0.80) * (0.68 * swell);
	} else if (style == 59) {
		// Fade the primary ray smoothly across the vertical seams.
		float rib = 0.046 * sin(TAU * (p.x / FLUTE_PITCH - 0.5));
		return -flute_light(uv) * vec2(0.99, 0.59) - vec2(rib, 0.0);
	} else if (style == 60) {
		vec2 q = (uv - LENS_CENTRE) * size / span;
		float travel;
		float focus = lens_focus(length(q), azimuth(q), travel);
		return radial_motion(q, 0.14, -1.19 * focus, 0.42 * cos(travel));
	}

	// Coloured panes, polished jade, silk, liquid metal and diffraction foil
	if (style == 78) {
		// Interpolate the light path over whole panes, including the lead seams.
		float seed = 0.27 + 0.46 * value_noise(p / 186.0);
		return 0.71 * pane_light(p / 34.0, seed);
	} else if (style == 80) {
		vec2 q = turn(p, -0.53) * vec2(0.004, 0.0068);
		vec2 tilt = vec2(sin(0.77 * t), cos(0.96 * t + 0.43 * sin(0.63 * t)));
		float layer = sin(1.24 * t + 2.62 * q.x - 1.83 * q.y + 2.4 * value_noise(q));
		return turn(tilt * (0.59 + 0.34 * layer) + vec2(0.28 * layer, -0.18 * layer), 0.53);
	} else if (style == 99) {
		float tension;
		float fold = silk_fold(p, 0.78 * t, tension);
		return vec2(0.78 * sin(fold), 0.55 * sin(tension) + 0.22 * cos(fold));
	} else if (style == 61) {
		// Reflect the screen in a rolling normal, before the fine embossing.
		vec2 slope = chrome_slope(p / 179.0 + vec2(-0.40, 0.36) * t);
		vec3 normal = normalize(vec3(0.48 * slope, 1.0));
		return 0.93 * reflect(vec3(0.0, 0.0, -1.0), normal).xy;
	} else if (style == 93) {
		vec2 axis = turn(p, 0.51);
		float roll = axis.x * 0.012 + 1.03 * sin(axis.y * 0.016);
		float tilt = sin(1.07 * t - 0.006 * axis.x + 0.004 * axis.y);
		float flex = cos(0.82 * t + 0.012 * axis.y + 0.62 * sin(roll));
		return turn(vec2(0.64 * tilt, 0.84 * flex), -0.51);
	}

	// Ice refracts across the thaw line. Hot air rises above the moving crust.
	if (style == 100) {
		float glaze = value_noise(p / 178.0);
		float thaw = 0.78 * t + 2.1 * glaze - 0.011 * p.x + 0.016 * p.y;
		float mist = 0.72 * t + 0.013 * p.x - 0.016 * p.y + 2.0 * glaze;
		return turn(vec2(0.73 * sin(thaw), 0.68 * cos(mist)), 0.59);
	} else if (style == 101) {
		float heave = value_noise(p / 190.0);
		float press = 0.84 * t - 0.013 * p.x + 0.019 * p.y + 1.6 * heave;
		float plume = 0.019 * p.x + 0.010 * p.y + 0.67 * t;
		return vec2(0.42 * sin(press) + 0.29 * cos(plume), 0.72 * cos(plume + 1.3 * heave) + 0.19 * sin(press));
	} else if (style == 102) {
		return 0.71 * coral_tide(p / 103.0);
	}

	// Knitted cables, combed pigment, registration rollers and paired buses
	if (style == 103) {
		vec2 strain = knit_strain(p * 0.68);
		return vec2(0.71, 0.61) * strain + vec2(0.24, 0.26) * strain.yx;
	} else if (style == 104) {
		vec2 q = turn(p, 0.147) / vec2(152.0, 217.0);
		float rake = marble_rake(q);
		float comb = cos(2.97 * q.x - 0.66 * t + 1.18 * rake);
		return turn(vec2(0.61 * rake + 0.19 * sin(2.8 * q.y + 0.19 * t), 0.74 * comb), -0.147);
	} else if (style == 105) {
		vec2 v = turn(p, -0.41) / 104.0;
		float bend = sin(v.y * 0.62 - v.x * 0.57 + 0.53 * t);
		float roller = cos(0.57 * t - v.x * 1.27 + v.y * 0.45);
		return turn(vec2(0.83 * roller, 0.64 * bend), 0.41);
	} else if (style == 106) {
		// Rectangular pulses turn a corner in sequence.
		float feed = 1.57 * t - dot(p, vec2(0.008, -0.014));
		float back = 1.13 * t + 0.013 * p.y - 0.007 * p.x;
		return (smoothstep(vec2(-0.91), vec2(0.91), sin(vec2(feed, back))) - 0.5) * vec2(1.35, 1.04);
	} else if (style == 107) {
		vec2 q = turn((uv - 0.5) * size, -0.37) / 57.0;
		vec2 shift = vec2(0.49 * sin(q.y * 0.59 + 0.58 * 0.92 * t), 0.415 * cos(q.x * 0.69 - 0.51 * 0.92 * t));
		return turn(shift * 1.74, 0.37);
	} else if (style == 108) {
		// Light crosses the octagonal table and the four pairs of bevels.
		vec2 q = abs(uv - 0.5);
		float cut = max(max(q.x, q.y), 0.707107 * (q.x + q.y));
		float strip = sin(0.81 * t - 11.0 * cut);
		float opening = cos(0.94 * t + 5.2 * (uv.x + uv.y));
		return turn(vec2(0.74 * strip, 0.64 * opening), 0.47 * sin(0.64 * t) - 0.31);
	} else if (style == 109) {
		vec2 v = turn((uv - 0.5) * size / 194.0, -0.64);
		return vec2(1.08, 0.68) * film_flow(v);
	} else if (style == 110) {
		vec2 q = (uv - 0.5) * vec2(max(1.07, size.x / size.y), 1.0);
		return vec2(0.53, 0.91) * aurora_current(q);
	} else if (style == 111) {
		vec2 q = p / 96.0;
		float wave = 0.92 * t + 0.88 * q.y - 0.55 * q.x;
		float arc = cos(PI * q.x + 0.61 * sin(wave));
		float opening = 0.52 + 0.36 * sin(wave);
		return vec2(0.65 * sin(0.76 * t - q.y + 0.46 * arc), opening * arc - 0.28 * cos(wave));
	}
	return vec2(0.0);
}

// Morph the two live displacement fields before sampling the lettering.
// Equal-power weights sustain motion through the middle of the dissolve.
vec2 screen_offset(int from_mode, int to_mode, float blend, vec2 uv, vec2 size) {
	vec2 offset = screen_motion(from_mode, uv, size);
	if (blend > 0.0 && from_mode != to_mode) {
		vec2 weights = sin(vec2(1.0 - blend, blend) * (0.5 * PI));
		offset = offset * weights.x + screen_motion(to_mode, uv, size) * weights.y;
	}
	// Round off peaks where two waves reinforce one another.
	float excess = dot(offset, offset) - 1.0;
	offset *= inversesqrt(1.0 + 0.5 * (excess + sqrt(excess * excess + 0.04)));
	// Ease out of the fixed rim so a toolbar near the edge cannot fold back.
	float travel = min(24.0, 0.03 * min(size.x, size.y));
	vec2 border = min(uv, 1.0 - uv) * size;
	vec2 margin = min(vec2(1.0), border / (5.0 * travel));
	return offset * margin * (2.0 - margin) * travel / size;
}
