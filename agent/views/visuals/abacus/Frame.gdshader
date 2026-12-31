shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

uniform float phase;
uniform sampler2D layout_map : filter_nearest, repeat_disable;
uniform vec3 pulse;
uniform float wave;
uniform float assembly;
uniform vec4 curvature;
varying vec3 point;
varying vec2 joint;
varying flat float finish;

void vertex() {
	point = VERTEX;
	joint = VERTEX.xy - UV2;
	finish = round(COLOR.r * 255.0);
	float reach = 0.18 + 0.82 * smoothstep(0.0, 0.63, assembly);
	float slide = smoothstep(0.20, 0.93, assembly);
	// The upper and lower rails travel different distances. They share
	// a common pivot at the counting beam and lock against the collars.
	const float beam = 0.86;
	float spread = UV2.y > beam ? 0.28 : 0.16;
	vec3 flat_pose = VERTEX;
	flat_pose.x += UV2.x * (reach - 1.0);
	flat_pose.y += (UV2.y - beam) * (mix(spread, 1.0, slide) - 1.0);
	flat_pose *= smoothstep(0.0, 0.086, assembly);
	if (curvature.x > 0.0) {
		// The three long rails are continuous strips. Every other part
		// (ruby, collar, pivot) turns rigidly with its attachment point.
		float x = UV2.x;
		float offset = joint.x;
		bool strip = finish == 2.0 || (finish == 1.0 && abs(joint.x) < 0.0001);
		float lock = smoothstep(0.24, 0.99, curvature.w);
		if (strip) {
			x *= mix(1.0, 4.5 / (finish == 2.0 ? 4.54 : 4.91), lock);
		} else if (abs(x) > 4.69) {
			// Twin halves of a clasp meet exactly opposite the middle rod.
			float side = sign(x);
			x -= side * 0.20 * lock;
			offset = mix(offset, offset * 0.62 - 0.158 * side, smoothstep(0.92, 1.0, curvature.w));
		}
		float angle = x * curvature.x;
		float half_sine = sin(0.5 * angle);
		mat2 axes = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		vec2 socket = vec2(curvature.y * sin(angle), 2.0 * curvature.y * half_sine * half_sine - curvature.z);
		VERTEX.xy = socket + axes * vec2(offset, VERTEX.y);
		NORMAL.xy = axes * NORMAL.xy;
		VERTEX *= smoothstep(0.0, 0.97, assembly);
	} else {
		VERTEX = flat_pose;
	}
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
	float hammer = stone_noise(point.xy * 146.0 + grain * 0.74);
	float polish = 0.735 + 0.095 * sin(7.0 * x) + 0.12 * grain + 0.12 * hammer;
	vec3 gold = brass(n, r, polish) + vec3(1.0, 0.83, 0.59) * 0.64 * sweep;
	vec3 color = gold;
	vec3 enamel = vec3(0.012, 0.063, 0.069);
	vec3 leaf = mix(gold, vec3(1.0, 0.78, 0.39), 0.42);
	if (finish == 1.0 || finish == 2.0 || finish == 3.0) {
		float rim = smoothstep(0.142, 0.172, y);
		float fine = band(y - 0.111, 0.004, aa);
		float light = sparkle(r, vec3(-0.61, 0.72, 0.28), 12.0);
		color = enamel * 0.67 + vec3(0.055, 0.125, 0.14) * (grain + 0.3 * cos(y * 38.0));
		color += vec3(0.16, 0.24, 0.27) * (light + sweep * 0.42);
		if (finish == 1.0) {
			// Interlocking gilded leaves and turquoise enamel centres.
			if (abs(joint.x) < 0.0001) {
				// As the metal unfolds, a second, finer filigree is revealed.
				float denser = point.y < 0.0 ? 3.0 : 1.222222;
				x *= mix(1.0, denser, smoothstep(0.0, 0.88, curvature.w));
			}
			float cycle = x * 2.0;
			float dx = abs(fract(cycle + 0.5) - 0.5) * 0.5;
			float stem = sin(x * TAU * 2.0);
			float leaf_edge = band(y - abs(stem) * 0.077, 0.004, aa);
			float heart = abs(dx - 0.125) + y * 1.25;
			float lozenge = band(heart - 0.042, 0.004, aa);
			float petal = band(heart, 0.025, aa);
			float rivet = band(dx + y, 0.021, aa);
			color = mix(color, leaf, max(leaf_edge * 0.68, lozenge * 0.74));
			color = mix(color, vec3(0.02, 0.56, 0.47), 0.95 * petal);
			color = mix(color, leaf, rivet);
		} else if (finish == 2.0) {
			float gap = abs(fract(x + 0.5) - 0.5);
			float diamond = band(abs(gap - 0.5) + y - 0.065, 0.006, aa);
			float trim = band(y, 0.004, aa) * smoothstep(0.20, 0.32, gap);
			fine *= smoothstep(0.18, 0.30, gap);
			color *= 0.52;
			color = mix(color, gold, 0.86 * max(trim, diamond));
			color += vec3(1.0, 0.56, 0.12) * pulse.z * exp(-abs(x - pulse.x) * 5.0 - y * 8.0);
		}
		if (finish == 3.0) {
			float rim_dist = max(abs(x), y);
			fine = band(rim_dist - 0.172, 0.006, aa) + band(rim_dist - 0.119, 0.003, aa);
			rim = smoothstep(0.186, 0.214, rim_dist);
		}
		color = mix(color, gold, max(rim, fine));
	} else if (finish == 4.0) {
		float azimuth = atan(joint.y, joint.x + 0.00001);
		float radius = length(joint) / 0.092;
		float facets = 0.5 + 0.5 * cos(floor(azimuth * 12.0 / TAU) * 2.09 + 3.8 * r.x);
		float glint = sparkle(r, vec3(-0.4, 0.4, 0.65), 38.0);
		color = mix(vec3(0.26, 0.004, 0.026), vec3(0.97, 0.022, 0.042), 0.36 + 0.53 * facets * radius);
		color += vec3(0.71, 0.16, 0.028) * exp(-abs(radius - 0.72) * 9.0) * max(0.0, -n.y);
		color += vec3(1.0, 0.92, 0.78) * glint;
	} else if (finish == 7.0) {
		// The two leaves of each corner shoe share a common engraving.
		vec2 q = abs(joint);
		float along = max(q.x, q.y);
		float across = min(q.x, q.y);
		float detail = max(aa, fwidth(across));
		float recess = max(band(across - 0.153, 0.007, detail), band(across - 0.126, 0.003, detail));
		float bead = length(vec2(along - (q.x > q.y ? 0.56 : 0.61), across));
		float socket = band(bead - 0.078, 0.008, detail);
		float petal = band(abs(along - 0.371) + abs(across - 0.048) - 0.05, 0.007, detail);
		color *= 0.83 + 0.17 * hammer;
		color = mix(color, enamel, 0.82 * max(recess * smoothstep(0.14, 0.26, along), max(socket, petal)));
		color += leaf * 0.61 * band(bead - 0.096, 0.004, detail);
	} else if (finish == 5.0) {
		color = gold + 0.23 * vec3(0.94, 0.65, 0.24) * max(0.0, n.y);
	} else if (finish == 6.0) {
		int column = int(round(4.0 - point.x));
		float shade = 0.0;
		vec3 bounce = vec3(0.0);
		for (int row = 0; row < 7; row++) {
			vec4 bead = texelFetch(layout_map, ivec2(row, column), 0);
			float contact = exp(-max(abs(point.y - bead.x) - 0.174, 0.0) * 12.5) * bead.w;
			shade = max(shade, contact);
			bounce += mix(vec3(0.014,0.25,0.18),vec3(0.43,0.15,0.01),bead.y) * contact;
		}
		color *= (0.80 + 0.22 * sin(phase * 0.82 + point.x * 1.8)) * (1.0 - 0.72 * shade);
		color += bounce * 0.65;
		color += vec3(1.0, 0.61, 0.18) * pulse.y * exp(-abs(point.x - pulse.x) * 7.0);
	} else if (finish == 0.0) {
		float line = band(y - 0.143, 0.009, aa) + 0.6 * band(y - 0.108, 0.003, aa);
		color *= 1.0 - 0.61 * line;
	}
	if (assembly < 1.0) {
		if (assembly <= 0.001) { discard; }
		float front = assembly * 7.8 - abs(point.x) - 0.44 * abs(point.y - 0.86);
		float light = exp(-abs(front) * 2.72) + 0.36 * (1.0 - assembly);
		color += vec3(1.0, 0.73, 0.24) * light;
	}
	vec2 echo = reflection_at(4.812 - point.y, point.x);
	float beam = 0.25 + 0.75 * max(0.0, n.z + n.y * 0.36);
	float latch = exp(-4.8 * abs(4.7 - abs(point.x)));
	color *= 1.0 - 0.69 * eclipse();
	color += vec3(1.0, 0.61, 0.151) * strike_light.x * (0.041 + 0.84 * latch) * beam;
	color += vec3(1.0, 0.774, 0.38) * (strike_light.y * 0.47 + echo.x * 0.83 + echo.y) * beam;
	float fuse = exp(-abs(point.y + 3.17) * 8.7);
	color += arrest() * (vec3(1.0, 0.62, 0.218) * (0.15 + 0.74 * fuse) * beam + 0.21 * gold);
	// Compress only the brightest reflections and keep their brass hue.
	float peak = max(max(color.r, color.g), color.b);
	float excess = max(0.0, peak - 0.91);
	color *= 1.0 - 0.67 * excess / (peak + 0.21);
	ALBEDO = color;
}
