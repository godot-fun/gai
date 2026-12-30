shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float phase;
uniform vec3 pulse;
uniform float wave;
uniform float assembly;
varying vec3 point;
varying flat float finish;

void vertex() {
	point = VERTEX;
	finish = round(COLOR.r * 255.0);
}

float band(float distance_to_line, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(distance_to_line));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	float x = UV.x;
	float y = abs(UV.y);
	float aa = max(0.001, fwidth(UV.y));
	float sweep = exp(-abs(point.x - wave + point.y * 0.47) * 1.7);
	float grain = stone_noise(UV * vec2(9.0, 48.0));
	float polish = 0.78 + 0.14 * sin(7.0 * x) + 0.13 * grain;
	vec3 gold = brass(n, r, polish) + vec3(1.0, 0.83, 0.59) * 0.64 * sweep;
	vec3 color = gold;
	if (finish == 1.0 || finish == 2.0 || finish == 3.0) {
		float rim = smoothstep(0.142, 0.172, y);
		float fine = band(y - 0.111, 0.004, aa);
		float light = sparkle(r, vec3(-0.61, 0.72, 0.28), 12.0);
		color = vec3(0.025, 0.043, 0.053) + vec3(0.07, 0.118, 0.105) * (grain + 0.3 * cos(y * 38.0));
		color += vec3(0.16, 0.24, 0.27) * (light + sweep * 0.42);
		if (finish == 1.0) {
			// Repeating lozenges and a double inlay along the lacquer rails.
			float repeat_x = abs(fract(x * 4.0 + 0.5) - 0.5) * 0.25;
			float key = band(repeat_x + y * 1.55 - 0.116, 0.004, aa);
			float core = band(repeat_x + y * 1.55, 0.025, aa);
			color = mix(color, gold * 0.83, 0.66 * max(key, core));
		} else if (finish == 2.0) {
			float gap = abs(fract(x + 0.5) - 0.5);
			float diamond = band(abs(gap - 0.5) + y - 0.065, 0.006, aa);
			float trim = band(y, 0.004, aa) * smoothstep(0.20, 0.32, gap);
			fine *= smoothstep(0.18, 0.30, gap);
			color *= 0.52;
			color = mix(color, gold, 0.86 * max(trim, diamond));
			color += vec3(1.0, 0.56, 0.12) * pulse.z * exp(-abs(x - pulse.x) * 5.0 - y * 8.0);
		}
		color = mix(color, gold, max(rim, fine));
	} else if (finish == 4.0) {
		color = vec3(0.68, 0.048, 0.014) * (0.76 + 0.42 * n.y) + sparkle(r, vec3(-0.4, 0.4, 0.65), 16.0);
	} else if (finish == 6.0) {
		color *= 0.74 + 0.26 * sin(phase * 0.82 + point.x * 1.8);
		color += vec3(1.0, 0.61, 0.18) * pulse.y * exp(-abs(point.x - pulse.x) * 7.0);
	} else if (finish == 0.0) {
		float line = band(y - 0.143, 0.009, aa) + 0.6 * band(y - 0.108, 0.003, aa);
		color *= 1.0 - 0.61 * line;
	}
	if (assembly < 1.0) {
		float front = assembly * 6.9 - 0.4 - abs(point.x) - 0.27 * abs(point.y - 0.86);
		front += 0.28 * (grain - 0.5);
		if (front < 0.0) { discard; }
		color += vec3(1.0, 0.73, 0.24) * 1.8 * exp(-front * 4.0);
	}
	ALBEDO = color;
}
