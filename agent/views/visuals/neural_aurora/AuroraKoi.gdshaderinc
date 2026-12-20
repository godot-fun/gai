// A travelling wave bends each spine. Body, fins and barbels sample its local
// moving frame so the fin roots keep their place when a fish banks.
vec3 koi_spine(float u, float phase, float beat, float radius) {
	float angle = phase + 1.94 * u;
	float sway = sin(beat - 5.8 * u);
	float orbit = radius + 0.022 * cos(angle * 2.0 - phase) + (0.004 + 0.009 * u + 0.028 * smoothstep(0.2, 1.34, u)) * sway;
	vec2 p = axis(angle) * orbit;
	return vec3(p, 0.11 * cos(angle + 0.1 * beat) + 0.036 * sin(beat - 4.4 * u));
}

vec3 koi(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float fish = floor(part / 12.0);
	float fin = mod(part, 12.0);
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float side = mod(fin, 2.0) * 2.0 - 1.0;
	float phase = fish * PI - 0.865 * t + s * TAU + 0.17 * sin(1.81 * t + fish * PI);
	float beat = t * 5.1 + fish * 2.3;
	float orbit = 0.279 + 0.029 * sin(t * 1.71 - 0.88 * fish);
	float along = u;
	float radial = 0.0;
	float lift = 0.0;
	float edge = sin(PI * u);
	power = 1.0;
	if (fin < 0.5) {
		float shoulder = sqrt(max(0.0, u * (1.0 - u)));
		float width = 0.181 * shoulder * (1.0 - 0.96 * u) + 0.007 * u;
		radial = width * v;
		lift = width * sqrt(max(0.0, 1.0 - v * v));
	} else if (fin < 1.5) {
		float fan = 0.575 + 0.117 * abs(v) - 0.153 * exp(-v * v * 19.0) + 0.11 * sin(2.89 * v + beat * 0.56);
		along = 0.91 + u * fan;
		radial = (0.011 + 0.129 * pow(u, 0.76)) * v + 0.019 * u * sin(4.7 * v - beat + 3.5 * u);
		lift = 0.055 * u * sin(5.0 * v - 4.0 * u + beat * 0.62);
		power = 1.0 - smoothstep(0.41, 1.0, u) * 0.77;
	} else if (fin < 5.5) {
		bool front = fin < 3.5;
		float scale = front ? 1.0 : 0.68;
		float paddle = 0.5 + 0.5 * cos(beat * 0.68 - 2.7 * u + side * 0.37);
		along = (front ? 0.247 : 0.616) + (0.324 * u + 0.111 * v * edge + 0.075 * v * u * u) * scale;
		radial = (0.044 + (0.109 + 0.041 * paddle) * u + 0.053 * edge * v) * scale * side;
		radial += 0.027 * sin(u * 5.95 + paddle + v) * u;
		lift = scale * (0.071 * edge + 0.085 * u * (paddle - 0.48) + 0.02 * v);
		power = smoothstep(0.0, 0.12, u) * (0.85 - 0.39 * u);
	} else if (fin < 6.5) {
		along = 0.32 + 0.71 * u;
		radial = edge * (0.018 * v + 0.033 * sin(beat - 6.0 * u));
		lift = 0.049 + 0.075 * edge;
		power = edge;
	} else if (fin < 8.5) {
		along = 0.024 - 0.079 * sin(PI * u) + 0.205 * u * u;
		radial = (0.016 + 0.071 * u + 0.019 * u * sin(3.5 * u + beat)) * side + 0.009 * v;
		lift = 0.018;
		power = 1.0 - u;
	} else {
		// Slipstream around the fin tips and long filaments streaming from the tail.
		float strand = fin - 9.0;
		along = 0.73 + u * (0.91 + 0.194 * strand);
		radial = u * (0.082 * (strand - 0.94) + 0.068 * sin(beat * 0.61 - 6.9 * u + strand)) + v * 0.038;
		lift = 0.082 * edge * cos(3.0 * u + strand);
		power = edge * (1.0 - u) * 1.48;
	}
	vec3 p = koi_spine(along, phase, beat, orbit);
	vec3 tangent = normalize(koi_spine(along + 0.002, phase, beat, orbit) - p);
	vec3 normal = normalize(vec3(tangent.y, -tangent.x, 0.0));
	vec3 dorsal = cross(normal, tangent);
	vec2 cross_section = turn(0.29 * sin(beat * 0.52 - 2.7 * along)) * vec2(radial, lift);
	p += normal * cross_section.x + dorsal * cross_section.y;
	p.yz = turn(0.27 * sin(t * 0.95)) * p.yz;
	p.x *= mix(0.94, 1.38, smoothstep(1.0, 1.47, max(extent.x, extent.y)));
	p.xy = turn(-0.081 + 0.14 * sin(t * 0.74) - portrait_amount() * 0.5 * PI) * p.xy;
	p.xy *= 0.96 / (1.0 - 0.39 * p.z);
	vec3 coral = mix(vec3(1.0, 0.265, 0.04), vec3(1.0, 0.058, 0.17), s);
	vec3 reef = mix(vec3(0.008, 0.91, 0.78), vec3(0.16, 0.25, 1.0), s);
	vec3 tip = fish < 0.5 ? vec3(1.0, 0.64, 0.18) : vec3(0.04, 0.88, 1.0);
	hue = mix(mix(coral, reef, fish), tip, 0.48 + 0.45 * cos(6.1 * along + v * 0.93));
	power *= 0.86 + 0.83 * p.z;
	return p;
}

vec3 koi_light(float part, vec2 uv, vec3 hue) {
	float fin = mod(part, 12.0);
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float w = abs(v);
	vec3 ivory = vec3(1.0, 0.81, 0.54);
	vec3 rim = mix(hue, ivory, 0.42);
	if (fin < 0.5) {
		float row = asin(clamp(v * 0.986, -1.0, 1.0)) * 4.8;
		float arch = sqrt(max(0.0, 1.0 - pow(2.0 * abs(fract(row) - 0.5), 2.0)));
		float cell = u * 19.2 - 0.55 * arch + floor(row) * 0.5;
		float scale = line(sin(cell * PI), 0.125) * smoothstep(0.18, 0.3, u);
		float pigment = turbulence(vec2(uv.x * 7.48 + part * 1.1, v * 1.87));
		float fleck = 0.83 * smoothstep(0.57, 0.714, pigment) * smoothstep(0.15, 0.34, u);
		vec3 iridescent = mix(hue, vec3(0.91, 0.91, 1.0), fleck);
		float sheath = 0.117 + 0.34 * pigment + 0.68 * line(1.0 - w, 0.037);
		sheath *= 0.63 + 0.48 * pow(abs(cos(PI * cell)), 2.0);
		vec3 light = iridescent * sheath * (0.49 + 0.72 * pigment);
		light += rim * scale * (0.38 + 0.21 * cos(11.6 * u + 2.9 * v - age * 2.3));
		light += rim * (0.32 * line(u - 0.241 + v * v * 0.074, 0.009) + 0.48 * line(u - 0.014, 0.008));
		float edge = 0.58 + 0.13 * sin(11.0 * u - age * 1.7);
		light += rim * (0.23 * line(edge - w, 0.055) + 0.145 * line(v, 0.073)) * smoothstep(0.14, 0.32, u);
		light += hue * 0.16 * pow(abs(cos(12.1 * u + 2.68 * v + age * 1.64)), 12.0);
		vec2 eye = vec2((u - 0.114) * 69.0, (w - 0.715) * 5.33);
		float r = length(eye);
		light *= smoothstep(0.85, 1.55, r);
		light += ivory * (0.71 * line(r - 0.92, 0.128) + 0.94 * exp(-length(eye + vec2(0.28)) * 7.1));
		return light;
	}
	if (fin > 6.5) {
		float twist = v + 0.38 * sin(9.73 * u - 3.1 * age + part);
		float glow = fin < 8.5 ? 0.61 * line(v, 0.134) : 0.61 * line(twist, 0.037) + 0.136 * line(twist + 0.36, 0.07);
		return rim * glow;
	}
	float folds = v + 0.112 * sin(5.3 * u + 3.0 * v - 2.81 * age + part);
	float membrane = noise(vec2(4.3 * u - 1.24 * flow_time, 28.0 * folds));
	float rays = line(sin(24.0 * folds + u * 1.8), 0.127);
	float gauze = (0.044 + 0.32 * membrane * membrane + 0.33 * rays) * (1.0 - 0.42 * w);
	float border = 0.62 * line(1.0 - w, 0.033) + 0.41 * line(1.0 - u, 0.011);
	return hue * gauze + rim * (border + 0.12 * rays * membrane);
}
