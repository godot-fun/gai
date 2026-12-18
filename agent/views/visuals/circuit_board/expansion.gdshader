shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// Slot -1 is the graphics card. Each DIMM receives all four fronts so
// the incoming light can bounce off the opposite heat spreader.
uniform int slot = -1;
uniform vec4 fronts;
uniform vec4 signal_color : source_color;
uniform vec3 leader;
uniform float clock;
uniform float tracking;
#include "supply.gdshaderinc"

varying vec3 local;
varying vec3 pos;
varying vec3 normal_world;

void vertex() {
	local = VERTEX;
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = mat3(MODEL_MATRIX) * NORMAL;
}

vec3 spectrum(float hue) {
	vec3 channels = 0.5 + 0.5 * cos(TAU * (hue - vec3(0.0, 0.3333, 0.6667)));
	return pow(channels, vec3(1.65)) + vec3(0.046, 0.056, 0.082);
}

vec3 strip_light(int index, float z) {
	float s = clamp(z / 302.0 + 0.5, 0.0, 1.0);
	float u = index % 2 == 0 ? s : 1.0 - s;
	float behind = fronts[index] - u;
	float charged = smoothstep(-0.075, 0.075, behind);
	float head = exp(-abs(behind) * 17.0);
	float hue = 0.84 + 0.225 * float(index) + 0.33 * u - clock * 0.09;
	vec3 rgb = spectrum(hue);
	float cell = 0.5 + 0.5 * cos(z * TAU / 10.0);
	float die = 0.12 * cell - 0.048 - 0.13 * pow(1.0 - cell, 18.0);
	vec3 light = rgb * (0.92 + die + 0.20 * sin(7.0 * u - clock * 2.9));
	light += (rgb + vec3(0.65)) * head;
	return mix(vec3(0.06, 0.107, 0.159), light, charged) + head * vec3(0.58);
}

void fragment() {
	vec3 n = normalize(normal_world);
	vec3 v = normalize(CAMERA_POSITION_WORLD - pos);
	vec3 r = reflect(-v, n);
	float glancing = pow(1.0 - clamp(abs(dot(v, n)), 0.0, 1.0), 3.0);
	float diffuse = max(0.0, dot(n, normalize(vec3(-0.45, 0.81, 0.52))));
	float key = pow(max(0.0, dot(r, normalize(vec3(0.24, 0.90, -0.53)))), 9.0);
	float line = pow(max(0.0, 1.0 - abs(r.x + 0.39)), 14.0);
	float warm = pow(max(0.0, dot(r, normalize(vec3(0.5, 0.30, 0.7)))), 14.0);
	vec3 softbox = key * vec3(0.49, 0.65, 0.88) + line * vec3(0.18, 0.4, 0.65) + warm * vec3(1.0, 0.61, 0.31);
	vec3 accent = mix(signal_color.rgb, vec3(0.13, 0.64, 1.0), 0.17);
	vec3 delta = pos - leader;
	float spill = tracking / (1.0 + 0.001 * dot(delta, delta));
	float lit = 0.38;
	float etch = cos(local.z * 3.66 + local.x * 1.37 + local.y * 4.0);
	etch *= 1.0 - smoothstep(0.6, 2.2, fwidth(local.z + local.x + local.y));
	int finish = int(UV.x + 0.5);
	vec3 pigment = COLOR.rgb;
	vec3 color = pigment * (0.46 + diffuse * 0.57) + glancing * vec3(0.14, 0.22, 0.35);
	float distance_to_cpu = length(pos.xz);
	float voltage = voltage_at(distance_to_cpu);
	vec3 rgb = vec3(0.0);
	if (slot >= 0) {
		rgb = strip_light(slot, local.z) * voltage;
	}
	if (finish == 1) {
		color = pigment * (0.41 + diffuse * 0.65 + etch * 0.042);
		color += softbox * (0.28 + 0.23 * pigment.b) + glancing * vec3(0.30, 0.42, 0.49);
	} else if (finish == 2) {
		color = mix(accent, vec3(0.97, 0.99, 1.0), 0.18) * (0.88 + ignition * 0.49);
		lit = 0.0;
	} else if (finish == 5) {
		color = vec3(0.008, 0.013, 0.021);
	} else if (finish == 7) {
		float weave = sin((local.x + local.z + local.y) * 2.7) * cos((local.x - local.z - local.y) * 2.7);
		color = color * (0.68 + 0.13 * weave) + softbox * 0.13;
		if (UV.y > 0.5) {
			// The open fan well has a row of cooling slots between each pair of rings.
			vec2 p = local.xz + vec2(144.0, 0.0);
			float sector = atan(p.y, p.x) * (96.0 / TAU);
			float x = fract(sector) - 0.5;
			float y = mod(-local.y + 1.5, 14.0) - 7.0;
			float edge = max(abs(x) * 4.24 - 1.29, abs(y) - 4.83);
			float recess = 1.0 - smoothstep(-0.085, 0.075, edge);
			float lip = exp(-abs(edge) * 7.2);
			float divider = smoothstep(0.38, 0.49, abs(x));
			float index = 1.0 - smoothstep(0.22, 0.31, abs(y + 3.52));
			index *= (1.0 - smoothstep(0.12, 0.21, abs(x))) * step(2.0, mod(floor(sector), 3.0));
			vec3 finish_color = color * (1.0 - 0.73 * recess + 0.28 * divider);
			finish_color += lip * (0.26 * softbox + vec3(0.09, 0.14, 0.21)) * (0.8 + x);
			finish_color += vec3(1.0, 0.53, 0.17) * index * (0.64 + 0.37 * spill);
			color = mix(color, finish_color, 1.0 - smoothstep(0.13, 0.44, fwidth(sector)));
		}
	} else if (finish == 9) {
		// A frosted cap, with a hotter spine and discrete diodes underneath.
		float spine = exp(-abs(local.x) * 0.34);
		color = rgb * (1.12 + 0.56 * spine + 0.47 * ignition);
		color += (0.13 * glancing + 0.11 * spine) * length(rgb);
		lit = 0.0;
	} else if (finish == 10) {
		vec2 p = vec2(mod(local.x + 72.0, 144.0) - 72.0, local.z);
		float a = atan(p.y, p.x);
		float phase = 0.5 + 0.5 * cos(2.0 * a - clock * 4.2);
		color = mix(vec3(0.35, 0.31, 1.0), accent, phase);
		color *= 0.83 + 0.28 * sin(6.0 * a + clock * 2.0) + ignition * 0.55;
		color += 0.60 * pow(phase, 12.0);
		lit = 0.0;
	} else if (finish == 11) {
		float radius = length(local.xz);
		float rib = pow(0.5 + 0.5 * cos(radius * 1.8), 7.0);
		float edge = 1.0 - smoothstep(0.01, 0.075, min(UV.y, 1.0 - UV.y));
		color = pigment * (0.42 + 0.49 * diffuse + 0.13 * rib);
		color += softbox * (0.28 + 0.24 * glancing) + glancing * vec3(0.18, 0.30, 0.41);
		color += accent * smoothstep(38.0, 63.0, radius) * 0.18;
		color += (vec3(0.23, 0.31, 0.41) + softbox * 0.37) * edge;
		// At macro scale resolve the brushed ribs and the two narrow inlays.
		// The highlight follows the reflection of the actual moving pulse.
		float close = 1.0 - smoothstep(46.0, 136.0, length(pos - CAMERA_POSITION_WORLD));
		if (close > 0.001) {
			float chord = min(UV.y, 1.0 - UV.y);
			float lines = radius * 11.3 + 0.12 * sin(local.x * 2.4);
			float brushed = cos(lines) * (1.0 - smoothstep(0.7, 2.9, fwidth(lines)));
			float copper = 1.0 - smoothstep(0.005, 0.012, abs(chord - 0.094));
			float band = 1.0 - smoothstep(0.013, 0.022, abs(chord - 0.062));
			float edge_light = exp(-chord * 18.0);
			float mark = (1.0 - smoothstep(0.10, 0.22, abs(radius - 59.0))) * smoothstep(0.14, 0.18, chord);
			float flash = pow(max(dot(r, normalize(-delta)), 0.0), 21.0);
			vec3 inlay = mix(vec3(0.91, 0.48, 0.17), vec3(1.0, 0.89, 0.59), glancing);
			color *= 1.0 + close * (brushed * 0.07 - 0.15 * band);
			color += close * (inlay * copper * 0.63 + accent * mark * 0.58);
			color += close * spill * (accent + vec3(0.25)) * (flash * 1.7 + edge_light * 1.5);
		}
	}
	if (slot >= 0) {
		float halo = exp(-abs(78.0 - local.y) * 0.049);
		float strip = exp(-abs(55.0 - local.y) * 0.18);
		color += rgb * (halo * 0.49 + strip * 0.21);
		int across = slot + (local.x > 0.0 ? -1 : 1);
		if (across >= 0 && across < 4 && local.y < 71.0 && finish != 9) {
			float bounce = (0.08 + 0.14 * glancing) * smoothstep(5.0, 34.0, local.y);
			color += strip_light(across, local.z) * bounce * voltage;
		}
		if (finish == 7 && local.y < 50.0) {
			// Identification etch and a narrow contact index on each die.
			float chip = mod(local.z, 35.0);
			float row = floor((local.y - 35.5) * 0.69);
			float serial = floor(chip * 2.31);
			float seed = floor(local.z / 35.0) + float(slot * 11);
			float mark = fract((serial * 0.37 + seed) * (serial * 0.05 + 0.13 * row));
			float stamp = step(0.32, mark) * step(0.15, fract(chip * 2.31));
			stamp *= step(7.0, chip) * step(chip, 21.5 - 2.4 * row) * step(0.44, fract((local.y - 35.5) * 0.69));
			stamp *= step(0.0, row) * step(row, 2.0);
			float pin = 1.0 - smoothstep(0.54, 0.66, length(vec2(chip - 27.0, local.y - 42.5)));
			float band = 1.0 - smoothstep(0.057, 0.11, abs(local.y - 33.7));
			float close = 1.0 - smoothstep(0.10, 0.38, fwidth(local.z));
			color += vec3(0.25, 0.30, 0.36) * stamp * close;
			color += vec3(0.63, 0.36, 0.16) * (pin + band * 0.49) * close;
		}
		color *= 0.63 + 0.37 * smoothstep(2.0, 27.0, local.y);
	} else {
		color += accent * (0.06 * ignition + 0.11 * glancing);
		if (finish == 11) {
			// Reflected halo on the actual blades as the front crosses each rotor.
			float edge = smoothstep(37.0, 65.0, length(local.xz));
			color += ignition * voltage * mix(vec3(0.34, 0.22, 0.82), accent, edge) * (0.10 + 0.44 * edge * edge);
		}
	}
	float lamp = finish == 2 || finish == 9 || finish == 10 ? 1.0 : 0.0;
	color *= mix(mix(0.51, 0.04, lamp), 1.0, voltage);
	color += vec3(0.029, 0.061, 0.10) * (0.58 + glancing) * (1.0 - voltage);
	float contact = contact_flash(distance_to_cpu);
	color += contact * (0.36 * accent + vec3(1.0, 0.62, 0.28)) * (0.19 + 0.75 * glancing + 1.12 * lamp);
	color += accent * spill * (0.23 + 0.65 * max(0.0, dot(n, normalize(-delta))));
	ALBEDO = color * lit;
	EMISSION = color * (1.0 - lit);
}

void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
