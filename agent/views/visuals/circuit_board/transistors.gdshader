shader_type spatial;
render_mode unshaded, cull_disabled;

uniform mat4 to_die;
uniform vec3 spark;
uniform vec4 pulse : source_color;
uniform float clock;
uniform float boost;
uniform float sweep;
uniform float buildup;
uniform float field;

varying vec4 activation;

varying vec3 pos;
varying vec3 normal_die;
varying vec3 eye;

void vertex() {
	float dt = sweep - INSTANCE_CUSTOM.x;
	float on = smoothstep(-0.017, 0.007, dt);
	float front = on * (1.0 - smoothstep(0.005, 0.085, dt));
	activation = vec4(on, front, INSTANCE_CUSTOM.yz);
	mat4 device = to_die * MODEL_MATRIX;
	pos = (device * vec4(VERTEX, 1.0)).xyz;
	normal_die = normalize(mat3(device) * NORMAL);
	eye = (to_die * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// The fine ridges disappear with distance, before they can flicker in a pan.
float ruled(float x, float width) {
	float aa = max(0.002, 0.52 * fwidth(x));
	return (1.0 - smoothstep(width - aa, width + aa, abs(fract(x) - 0.5))) * (1.0 - smoothstep(0.15, 0.50, aa));
}

// A buried pair of conductors incised into each silicon cell, with pads
// and a separate, travelling pulse on the return line.
vec3 substrate(vec3 accent, vec3 hot, float bit, float load) {
	vec2 q = mod(pos.xz + vec2(13.0, 11.0), vec2(26.0, 22.0)) - vec2(13.0, 11.0);
	float d = length(q);
	float pad = 1.0 - smoothstep(1.2, 1.75, d);
	float pad_ring = 1.0 - smoothstep(0.05, 0.38, abs(d - 1.05));
	float rails = ruled(pos.x / 6.5, 0.028) + ruled(pos.z / 5.5, 0.035);
	float port = ruled(pos.x / 26.0 + 0.5, 0.020) + ruled(pos.z / 22.0 + 0.5, 0.017);
	float link = ruled((abs(q.x) + abs(q.y)) / 10.0 - 0.3, 0.023);
	link *= 1.0 - smoothstep(6.0, 8.0, d);
	vec3 bed = vec3(0.015, 0.034, 0.078) + vec3(0.037, 0.062, 0.13) * rails;
	bed += (accent * 0.12 + vec3(0.034, 0.072, 0.14)) * port;
	bed += hot * (0.17 + 0.33 * load) * (pad_ring + 0.68 * link);
	bed += accent * (0.33 * bit * (link + rails) + pad * load);
	return bed;
}

void fragment() {
	vec3 n = normalize(normal_die);
	vec3 v = normalize(eye - pos);
	vec3 r = reflect(-v, n);
	float spec = pow(1.0 - clamp(abs(dot(v, n)), 0.0, 1.0), 3.0);
	float key = pow(max(0.0, dot(r, normalize(vec3(-0.42, 0.72, 0.18)))), 7.0);
	float strip = pow(max(0.0, 1.0 - abs(r.z + 0.24)), 15.0);
	float kicker = pow(max(0.0, dot(r, normalize(vec3(0.89, -0.33, -0.52)))), 11.0);
	float band = pow(max(0.0, 1.0 - abs(r.y - 0.2)), 16.0);
	float up = abs(n.y);
	vec3 delta = spark - pos;
	float light = 1.0 / (1.0 + dot(delta, delta) * 0.0012);
	float facing = max(0.0, dot(n, normalize(delta)));
	vec3 accent = mix(pulse.rgb, vec3(0.15, 0.8, 1.0), 0.22);
	vec3 ultraviolet = vec3(0.43, 0.30, 1.0);
	vec3 hot = vec3(1.0, 0.47, 0.10);
	float cell = floor(pos.x / 26.0) * 1.4 + floor(pos.z / 22.0) * 2.7;
	float load = pow(0.5 + 0.5 * sin(3.7 * clock + cell), 4.0);
	float layer = floor((pos.y + 15.0) / 43.0);
	float axis = mod(layer, 2.0);
	float lane = mix(pos.x, pos.z, axis);
	float run = mix(pos.z, pos.x, axis);
	vec3 channel = mix(ultraviolet, accent, axis);
	channel = mix(channel, hot, step(0.5, mod(floor((lane + 4.0) / 8.0) + 2.0 * layer, 5.0)) * 0.14);
	if (layer == 3.0) {
		channel = mix(hot, ultraviolet, 0.28);
	}
	float flow = run * 0.068 + floor((lane + 4.0) / 8.0) * 2.2 - clock * 9.0;
	float wafer_flow = dot(pos.xz, vec2(0.059, -0.043)) - clock * 3.0;
	float bit = pow(0.5 + 0.5 * cos(pos.y < 22.0 ? wafer_flow : flow), 9.0);
	float line = ruled(pos.y * 0.46 + (pos.z + pos.x) * up * 0.27, 0.065);
	float radial = length(pos.xz);
	float collect = boost * exp(-radial * 0.012);
	float bore = 1.0 - smoothstep(80.0, 94.0, radial);
	float surge = bore * boost * exp(-abs(pos.y - spark.y) * 0.018);
	float reflections = pow(0.5 + 0.5 * sin(clock * 1.45 + pos.x * 0.052 - pos.z * 0.038), 2.0);
	float polish = ruled((pos.x + pos.z) * 0.74 + pos.y * 0.25, 0.08);
	float occlusion = mix(0.60, 1.0, smoothstep(0.0, 22.0, pos.y));
	int material = int(UV.x + 0.5);
	vec3 color = COLOR.rgb * (0.22 + up * 0.13);
	if (material == 1) {
		color = COLOR.rgb * (0.24 + up * 0.18 + strip * 0.54 + key + band * 0.76 + reflections * 0.25);
		color *= 1.0 - line * 0.32 - polish * 0.17;
		color += (vec3(0.19, 0.24, 0.33) + 0.29 * channel) * spec + hot * kicker * 0.82;
		color += vec3(0.20, 0.42, 0.69) * strip * 0.67;
		color += channel * (0.08 + 0.30 * bit) * (0.24 + band);
	} else if (material == 2) {
		color = mix(channel, accent, 0.18 + 0.49 * bit);
		color *= 0.62 + 0.53 * load + 0.62 * bit + collect;
		color += vec3(0.64) * (0.28 * bit + 0.82 * surge);
	} else if (material == 3) {
		color = substrate(accent, hot, bit, load);
	} else if (material == 4) {
		color = ultraviolet * (0.17 + 0.28 * load) + accent * (0.23 * line + spec * 0.52);
	} else if (material == 6) {
		color = mix(hot, channel, 0.48 * axis) * (0.54 + bit * 1.5) + vec3(0.39) * bit;
	} else if (material == 7) {
		color += vec3(0.14, 0.19, 0.34) * (line + 0.9 * strip + 1.3 * spec);
		color += channel * (0.05 + 0.52 * bit) * line;
	} else if (material == 8) {
		color = mix(channel * 0.58, accent, 0.12 + bit * 0.73) + vec3(0.67 * bit);
	}
	// A hot edge switches each gate. The bleached crest cools to a
	// persistent blue-violet glow as charge climbs to the next metal layer.
	if (field > 0.001) {
		float on = activation.x;
		float front = activation.y;
		float family = activation.z;
		float tap = 0.0;
		float rail = 0.0;
		if (family > 0.25) {
			tap = material == 8 ? 1.0 : (material == 2 || material == 6 ? 0.62 : 0.0);
			rail = material == 4 || material == 7 ? 0.35 : 0.11;
		} else {
			tap = material == 2 || material == 6 || material == 8 ? 0.66 : 0.0;
			rail = 0.075;
		}
		vec3 stored = mix(vec3(0.32, 0.19, 1.0), accent, 0.10 + 0.84 * activation.w);
		vec3 fire = mix(vec3(1.0, 0.23, 0.03), vec3(1.0, 0.72, 0.21), activation.w);
		float energized = 0.44 + 0.14 * on + 0.15 * front;
		vec3 bank = color * energized;
		bank += stored * on * (1.36 * rail + 1.46 * tap) * (1.0 - 0.83 * front);
		bank += fire * front * (0.15 + 0.77 * rail + 1.79 * tap);
		bank += vec3(0.76, 0.64, 0.46) * tap * pow(front, 2.0);
		if (radial < 64.0 && pos.y < 13.0) {
			float a = fract(atan(-pos.z, pos.x + 0.001) / TAU + 1.0);
			float dt = sweep - (0.78 * a + radial * 0.0023);
			float trace = smoothstep(-0.042, 0.034, dt);
			float arc = exp(-abs(dt) * 19.0);
			float linework = ruled(radial / 4.0, 0.035) + ruled(a * 64.0, 0.036);
			bank = color * (0.48 + 0.42 * trace);
			bank += (0.50 * accent * trace + vec3(1.0, 0.76, 0.35) * arc) * (tap * 2.6 + 1.27 * linework);
		}
		color = mix(color, bank, field) * (1.0 - buildup * 0.46);
	}
	color *= occlusion;
	color += accent * (0.18 + 0.61 * facing + 0.33 * spec) * light;
	color += hot * (0.18 * reflections + 0.20 * bit) * smoothstep(0.01, 0.7, light);
	if (pos.y > 136.0 && radial < 86.0 && field < 0.001) {
		float passage = exp(-abs(pos.y - spark.y) * 0.041);
		float flute = ruled(atan(pos.z, pos.x) * 64.0 / TAU, 0.034);
		color += (accent + vec3(0.10, 0.06, 0.0)) * passage * (0.33 + flute);
		if (material == 8 || material == 2) {
			color += vec3(1.0, 0.49, 0.1) * passage;
		}
	}
	color += surge * (hot * 0.40 + accent * (0.34 + 0.44 * bit));
	color += (accent + hot * 0.5) * collect * (0.11 + 0.25 * bit);
	float depth = distance(pos, eye);
	float haze = 1.0 - exp(-depth * 0.0047);
	vec3 mist = mix(vec3(0.042, 0.085, 0.19), vec3(0.18, 0.105, 0.33), smoothstep(0.0, 160.0, pos.y));
	mist += channel * 0.12 * reflections;
	ALBEDO = mix(color, mist * (1.0 - 0.24 * field), haze * (0.89 - 0.13 * field));
}
