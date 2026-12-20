// On alternate journeys the same four motions resolve into a new set of
// structures. Each uses the original particle IDs and the same time envelope.
vec3 hourglass(float h, float phase, float twist) {
	float u = 2.0 * h - 1.0;
	float v = abs(u);
	float side = sign(u);
	float y = 0.338 * u;
	float theta = TAU * fract(phase * 7.0) - 1.48 * twist;
	float r = 0.009 + 0.257 * smoothstep(0.0, 1.02, v);
	if (phase < 0.224) {
		y = (0.342 + 0.031 * floor(phase * 8.93)) * side;
		r = 0.262 + 0.014 * fract(phase * 17.86);
		theta = TAU * fract(h * 2.0) - 1.48 * twist;
	} else if (phase < 0.34) {
		theta = floor((phase - 0.224) * 34.48) * 0.5 * PI - 1.48 * twist + 0.044 * sin(28.0 * u);
		r = 0.281 + 0.014 * cos(28.0 * u);
	} else if (phase < 0.681) {
		// One continuous trajectory, including the individual impacts in the pile.
		float grain = 0.51 + 0.47 * twist - h;
		float width = sqrt(fract(phase * 41.3));
		float height = sqrt(clamp(-grain, 0.0, 1.0));
		float drop = clamp(grain * 5.31, 0.0, 1.0);
		float settle = smoothstep(0.18, 0.29, grain);
		y = -0.317 * height + 0.298 * drop * drop - settle * (0.104 * (1.0 - width) - 0.037);
		float cone = 0.231 * smoothstep(0.0, 1.0, height);
		r = (0.011 + cone + 0.218 * settle) * width;
	} else {
		theta = TAU * floor(phase * 79.0) / 25.0 + 1.68 * v * v - twist;
	}
	vec3 p = vec3(r * cos(theta), y, r * sin(theta));
	p.yz = turn(0.173 + 0.098 * sin(twist)) * p.yz;
	p.xy = turn(-0.241 + 0.31 * twist) * p.xy;
	return 0.905 * p;
}

// Carry a twisted bundle around a (2,3) torus knot. Its tube follows the
// instantaneous tangent so the three crossings remain distinct in projection.
vec3 trinity(float h, float phase, float twist) {
	float a = h * TAU - twist * 0.61;
	float r = 0.283 + 0.115 * cos(3.0 * a);
	vec3 p = vec3(r * axis(2.0 * a), 0.166 * sin(3.0 * a));
	vec3 normal = normalize(vec3(cos(3.0 * a) * axis(2.0 * a), sin(3.0 * a) * 0.69));
	vec2 tangent = 2.0 * r * axis(2.0 * a + PI * 0.5) - 0.345 * sin(3.0 * a) * axis(2.0 * a);
	vec3 binormal = normalize(cross(vec3(tangent, 0.498 * cos(3.0 * a)), normal));
	float fiber = 11.0 * a + TAU * floor(phase * 11.0) / 11.0 + 1.96 * twist;
	float width = 0.038 + 0.011 * (fract(phase * 11.0) - 0.5);
	p += width * (normal * cos(fiber) + binormal * sin(fiber));
	p.xz = turn(0.284 * sin(1.64 * twist)) * p.xz;
	p.xy = turn(-0.538 + twist) * p.xy;
	return p;
}

vec3 dandelion(float h, float phase, float twist) {
	float index = floor(h * 43.0);
	float along = fract(h * 43.0);
	float azimuth = index * 2.39996 + 0.47 * twist;
	float z = 1.84 * (index + 0.5) / 43.0 - 0.92;
	vec2 rad = axis(azimuth);
	vec3 tip = vec3(rad * sqrt(max(0.0, 1.0 - z * z)), z);
	vec3 x = vec3(-rad.y, rad.x, 0.0);
	vec3 y = cross(tip, x);
	float length_scale = 0.324 + 0.024 * sin(index * 41.31);
	float release = smoothstep(0.024, 0.627, twist - 0.32 * (1.0 + sin(index * 4.3)));
	vec3 p;
	if (phase < 0.447) {
		p = tip * along * length_scale + 0.011 * x * sin(PI * along);
	} else {
		float ray = TAU * fract(phase * 23.91);
		p = tip * (length_scale + 0.049 * along * along);
		p += (x * cos(ray) + y * sin(ray)) * 0.046 * along;
	}
	p += release * (0.249 * tip + vec3(0.391, -0.176, 0.0));
	p.yz = turn(0.069) * p.yz;
	return p;
}

// Four groups of eight edges. Rotate in two independent planes before
// projecting from four dimensions into three, then into the light buffer.
vec3 tesseract(float h, float phase, float twist) {
	float row = floor(h * 32.0);
	float edge = mod(row, 8.0);
	vec4 p = vec4(fract(h * 32.0), mod(edge, 2.0), mod(floor(edge * 0.5), 2.0), floor(edge * 0.25));
	if (row >= 24.0) { p = p.yzwx; }
	else if (row >= 16.0) { p = p.zwxy; }
	else if (row >= 8.0) { p = p.wxyz; }
	p = (2.0 * p - 1.0) * 0.189;
	p.xw = turn(twist * 1.39 + next_act.z * PI) * p.xw;
	p.yw = turn(0.61 - twist * 0.8) * p.yw;
	p.yz = turn(0.86 + twist * 0.97) * p.yz;
	p.xy = turn(-0.32 + twist * 0.33) * p.xy;
	p.xy += 0.0032 * axis(phase * TAU + h * 849.0);
	return p.xyz / (1.0 - p.w * 1.49);
}

vec2 figure(float h, float phase, float twist) {
	vec3 p;
	if (gesture == HELIX) {
		p = hourglass(h, phase, twist);
	} else if (gesture == LEMNISCATE) {
		p = trinity(h, phase, twist);
	} else if (gesture == SNOWFLAKE) {
		p = dandelion(h, phase, twist);
	} else {
		p = tesseract(h, phase, twist);
	}
	return p.xy / (1.0 - 0.49 * p.z);
}

vec3 figure_color(float h, float phase) {
	if (gesture == HELIX) {
		return phase > 0.339 && phase < 0.681 ? vec3(1.0, 0.436, 0.057) : mix(COLD, vec3(0.851, 0.956, 1.0), h);
	}
	if (gesture == LEMNISCATE) {
		float shine = 0.5 + 0.5 * sin(3.0 * TAU * h - age * 2.79);
		return mix(vec3(1.0, 0.071, 0.269), vec3(1.0, 0.741, 0.159), shine);
	}
	if (gesture == SNOWFLAKE) {
		return mix(vec3(0.046, 0.829, 0.572), vec3(1.0, 0.796, 0.372), smoothstep(0.393, 0.62, phase));
	}
	return mix(vec3(0.611, 0.108, 1.0), COLD, floor(4.0 * h) / 3.0);
}
