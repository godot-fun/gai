shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

uniform float clock;
uniform vec3 leader;
uniform float tracking;
uniform float after_hit;
#include "supply.gdshaderinc"
uniform float energy;
uniform float wave;
uniform vec4 signal_color : source_color;
uniform bool light_board;
varying vec3 pos;
varying vec3 local;
varying vec3 normal_world;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
	normal_world = mat3(MODEL_MATRIX) * NORMAL;
}

float line_at(float x, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(x));
}

float field(vec2 p) {
	return max(abs(p.x), abs(p.y));
}

// Softboxes reflected in the machined faces, with opposing warm and cool strips.
vec3 studio(vec3 r) {
	float left = pow(max(0.0, dot(r, normalize(vec3(-0.75, 0.63, 0.2)))), 8.0);
	float rim = pow(max(0.0, dot(r, normalize(vec3(0.65, 0.3, -0.7)))), 14.0);
	float strip = pow(max(0.0, 1.0 - abs(r.y - 0.25)), 12.0);
	return vec3(0.55, 0.82, 1.0) * left + vec3(1.0, 0.77, 0.49) * rim + strip * 0.55;
}

vec3 solder_mask(vec2 p, float aa, vec3 accent) {
	vec2 cell = abs(mod(p + 8.0, 16.0) - 8.0);
	float grid = line_at(min(cell.x, cell.y), 0.28, aa);
	float stud = line_at(length(cell), 1.0, aa);
	float silk = line_at(abs(abs(p.x) - abs(p.y)) - 34.0, 0.65, aa);
	float dist = length(p);
	float ring = line_at(dist - 169.0, 0.7, aa) * step(0.55, fract(atan(p.y, p.x + 0.001) * 48.0));
	float ao = smoothstep(90.0, 137.0, field(p));
	vec3 base = vec3(0.026, 0.055, 0.093);
	if (light_board) {
		base = mix(vec3(0.71, 0.78, 0.82), vec3(0.10, 0.18, 0.27), max(tracking, smoothstep(0.0, 0.33, ignition)));
	}
	vec3 marks = light_board ? vec3(-0.16) : vec3(0.055, 0.095, 0.135);
	base += marks * (0.27 * grid + 0.68 * stud + 0.52 * silk + ring);
	base *= mix(0.53, 1.0, ao);
	base += accent * (0.14 * exp(-abs(field(p) - 102.0) * 0.028) + 0.08 * exp(-abs(dist - wave) * 0.035));
	float pool = length(abs(p) - vec2(287.0));
	base += accent * exp(-abs(pool - 34.0) * 0.042) * (light_board ? 0.02 : 0.16);
	return base;
}

void fragment() {
	vec3 n = normalize(normal_world);
	vec3 view = normalize(CAMERA_POSITION_WORLD - pos);
	vec3 ray = reflect(-view, n);
	vec3 accent = signal_color.rgb;
	vec3 pigment = COLOR.rgb;
	float aa = max(0.12, 0.52 * length(fwidth(pos.xz)));
	float diffuse = max(0.0, dot(n, normalize(vec3(-0.42, 0.82, -0.35))));
	float fresnel = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 3.0);
	float ao = mix(0.50, 1.0, smoothstep(0.0, 14.0, pos.y));
	float proximity = exp(-abs(field(pos.xz) - 90.0) * 0.032);
	float radius = length(pos.xz);
	float sheen = exp(-abs(radius - wave) * 0.042);
	int finish = int(UV.x + 0.5);
	vec3 color = pigment * (0.53 + 0.6 * diffuse);
	if (finish == 1 || finish == 7 || finish == 12) {
		color = pigment * (0.42 + 0.48 * diffuse + studio(ray) * 1.1);
		color += (accent * 0.28 + vec3(0.24)) * fresnel;
		if (finish == 7) {
			float bars = fract((local.x + local.z) * 0.28);
			color *= mix(0.42, 1.0, smoothstep(0.1, 0.4, bars));
		}
	} else if (finish == 2 || finish == 6) {
		float pulse = 0.5 + 0.5 * sin(clock * 3.0 + dot(pos.xz, vec2(0.047, 0.078)));
		if (finish == 6) {
			vec2 rel = abs(pos.xz) - 287.0;
			pulse = pow(0.5 + 0.5 * cos(atan(rel.y, rel.x) * 2.0 - clock * 3.0), 4.0);
		}
		color = accent * (0.60 + 0.6 * pulse + 0.35 * energy) + pulse * 0.23;
	} else if (finish == 3 && n.y > 0.99) {
		color = solder_mask(pos.xz, aa, accent);
		color += studio(ray) * 0.14;
	} else if (finish == 8) {
		float phase = clock * 4.5 + dot(local.xz, vec2(0.27, 0.35));
		float flow = pow(0.5 + 0.5 * cos(local.y * 8.0 - phase), 4.0);
		color = accent * (0.35 + 0.7 * flow) + 0.4 * flow;
	} else if (finish == 4) {
		vec2 tile = (local.xz + 32.0) / 8.0;
		float pad = 1.0 - smoothstep(0.39 - aa / 8.0, 0.39 + aa / 8.0, field(fract(tile) - 0.5));
		float load = pow(0.5 + 0.5 * sin(dot(floor(tile), vec2(1.05, 0.7)) - clock * 4.1), 3.0);
		// Peripheral microcontacts on each cell become visible on final approach.
		vec2 inset = abs(fract(tile) - 0.5);
		float comb = smoothstep(0.22, 0.32, field(inset)) * step(0.42, fract(min(inset.x, inset.y) * 16.0));
		float detail = 1.0 - smoothstep(0.12, 0.65, aa);
		float rush = smoothstep(0.0, 0.045, after_hit) * exp(-abs(length(local.xz) - after_hit * 185.0) * 0.092);
		float level = mix(1.0, 0.50, tracking) + rush * 0.7;
		color = accent * level * (0.07 + pad * (0.29 + load * 0.57 + 0.14 * energy));
		color += vec3(0.63, 0.44, 0.31) * pad * detail * comb * 0.65;
		color += studio(ray) * 0.26 + (0.14 + 0.58 * rush) * exp(-length(local.xz) * 0.048);
	} else if (finish == 5) {
		color = light_board ? vec3(0.35, 0.40, 0.48) : vec3(0.009, 0.017, 0.032);
	} else {
		color += studio(ray) * 0.065 + vec3(0.11, 0.18, 0.28) * fresnel;
	}
	if (finish != 3 && finish != 5) {
		color *= ao;
		color += accent * (0.09 * proximity + 0.24 * sheen);
	}
	// Leave the socket warm while the board waits for the rising charge.
	float socket = exp(-length(pos.xz) * 0.036) * smoothstep(30.0, 54.0, pos.y);
	float voltage = voltage_at(radius);
	color *= mix(0.52 + 0.34 * socket, 1.0, voltage);
	if (voltage < 1.0) {
		float edge = smoothstep(0.26, 0.85, 1.0 - abs(n.y));
		if (finish == 2 || finish == 6 || finish == 8) {
			color *= 0.14 + 0.86 * voltage;
		}
		color += vec3(0.042, 0.085, 0.133) * (0.38 + 0.54 * edge + 0.47 * fresnel) * (1.0 - voltage);
	}
	if (ignition > 0.0) {
		float energized = finish == 2 || finish == 6 || finish == 8 ? 1.0 : 0.0;
		float relay = 0.24 * fresnel + 0.28 * sheen + 0.27 * proximity;
		if (finish == 1 && pos.y < 4.0) {
			relay += 0.53;
		}
		if (finish == 3) {
			float bus = exp(-abs(abs(pos.x) - abs(pos.z)) * 0.018);
			relay += 0.054 + 0.15 * bus;
		}
		// Light the collars, sockets and end contacts in their local metal.
		if (finish == 12) {
			vec3 tint = mix(accent, vec3(1.0, 0.47, 0.09), smoothstep(0.02, 0.36, pigment.r - pigment.b));
			color += ignition * voltage * (tint * 0.86 + vec3(0.19));
		}
		float contact = contact_flash(radius);
		color += ignition * voltage * (accent * relay + energized * (accent + vec3(0.52)));
		// The crest climbs the capacitor walls and catches the metal caps.
		float edge = smoothstep(1.0, 17.0, pos.y);
		color += contact * (accent * 0.33 + vec3(0.94, 0.54, 0.23) * edge) * (0.35 + 0.71 * fresnel + 0.55 * edge);
	}
	if (tracking > 0.0) {
		vec3 delta = leader - pos;
		float falloff = tracking / (1.0 + dot(delta, delta) * 0.004);
		float reflected = max(dot(n, normalize(delta)), 0.0);
		color += accent * falloff * (0.36 + reflected) * (finish == 4 ? 0.26 : (light_board ? 0.54 : 1.0));
		float fog = smoothstep(120.0, 710.0, distance(CAMERA_POSITION_WORLD, pos));
		fog *= 1.0 - smoothstep(0.03, 0.3, abs(view.y));
		color = mix(color, vec3(0.055, 0.19, 0.32), fog * tracking * 0.8);
	}
	// Leave the emissive elements independent of the directional shadow map.
	float lit = finish == 2 || finish == 4 || finish == 6 || finish == 8 ? 0.0 : 0.42;
	ALBEDO = color * lit;
	EMISSION = color * (1.0 - lit);
}

void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
