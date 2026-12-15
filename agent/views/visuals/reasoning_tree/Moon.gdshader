shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

uniform float marks[120];

// The observer sees a crescent at the first turn. More turns expose more of the
// illuminated hemisphere. The run's last pulse brings it to a full moon.
float ring(float distance, float radius, float width) {
	return 1.0 - smoothstep(width, width + max(fwidth(distance), 0.5), abs(distance - radius));
}

float star(vec2 p) {
	return exp2(-0.012 * dot(p, p)) + 0.67 * exp2(-0.0015 * dot(p, p))
			+ exp2(-1.4 * min(abs(p.x), abs(p.y)) - 0.04 * length(p));
}

// Older results turn into tiny enamel inlays. Sample only the closest mark,
// even when both rings are full. The outer ring advances counterclockwise.
vec4 inlay(vec2 p, float r) {
	bool outer = r > 105.0;
	float arc = atan(p.x, -p.y) / TAU * (outer ? -60.0 : 60.0);
	float cell = floor(arc + 0.5);
	int index = int(mod(cell, 60.0)) + (outer ? 60 : 0);
	float mark = marks[index];
	if (mark == 0.0) {
		return vec4(0.0);
	}
	float age = max(0.0, seconds - abs(mark) + 1.0 - FLIGHT_TIME);
	float pulse = exp(-age * 2.9);
	float rarity = float(index % 5 == 0);
	vec2 q = vec2((arc - cell) * 10.5, r - (outer ? OUTER_RING : INNER_RING));
	float diamond = abs(q.x) + abs(q.y) * (0.74 - rarity * 0.31);
	float core = 1.0 - smoothstep(1.1 + rarity, 2.2 + rarity, diamond);
	float spark = exp2(-dot(q, q) * 0.10) * (0.51 + pulse);
	float line = 0.26 * bell(q.y * 1.5);
	float alpha = (0.82 * core + spark + line) * smoothstep(0.0, 0.24, age);
	vec3 ink = outer ? jade(0.81) : gold(0.88);
	ink = mark < 0.0 ? ember() : mix(ink, gold(1.0), pulse);
	return vec4(ink, clamp(alpha, 0.0, 1.0));
}

vec4 moonlight(vec2 p, float complete) {
	const float R = 77.0;
	float r = length(p);
	float angle = mix(0.85 + 0.84 * activity.z * activity.z, PI, complete);
	vec3 normal = vec3(p / R, sqrt(max(0.0, 1.0 - dot(p, p) / (R * R))));
	float day = dot(normal, vec3(vec2(-0.883, 0.469) * sin(angle), -cos(angle)));
	float disc = (1.0 - smoothstep(R - 0.6, R + 0.7, r)) * smoothstep(-0.022, 0.013, day);
	float grain = fract(52.982 * fract(dot(p, vec2(0.06711, 0.00584))));
	// Gold leaf and thin concentric engravings, with one wandering glint.
	float engraving = smoothstep(0.53, 0.99, cos(r * 1.34 + 0.3 * sin(p.y * 0.14)));
	float corona = 0.15 * exp2(-r * r * 0.000064) + 0.14 * bell((r - R) * 0.050);
	float rim = ring(r, R, 0.13) * 0.58 + ring(r, R + 9.0, 0.02) * 0.30;
	float orbit = 1.37 + 0.25 * seconds;
	float light = 0.80 * star(p - (R + 9.0) * vec2(sin(orbit), cos(orbit)));
	float etch = disc * (0.54 + 0.15 * grain + 0.088 * engraving + 0.14 * normal.z);
	float brightness = etch + rim + light + corona * (night ? 1.0 : 0.4);
	vec3 tint = gold(0.69 + 0.20 * day - 0.22 * normal.y + 0.05 * engraving + light);
	if (r > 90.0 && r < 121.0) {
		vec4 mark = inlay(p, r);
		tint = mix(tint, mark.rgb, mark.a);
		brightness += mark.a;
	}
	return vec4(tint, clamp(brightness, 0.0, 1.0));
}

// Low, layered mist stays close to the far surface of the pond. The bands
// turn around each other at different speeds rather than following the tree.
float vapor(vec2 p) {
	float t = seconds * 0.17;
	float x = 0.0097 * p.x;
	float y = -0.021 * p.y;
	float bend = sin(t + x + 0.52 * sin(y)) + 0.57 * cos(x * 1.76 - t * 0.54 + y);
	float fog = 0.67 * bell(1.54 * (y - 1.13 - 0.52 * bend));
	fog += 0.39 * bell(3.18 * (y - 0.82 - 0.27 * bend - 0.21 * sin(x * 3.86 - t * 2.1)));
	fog += 0.46 * bell(0.83 * (y - 1.64 + 0.54 * cos(x * 1.43 - t * 0.68 + y * 0.4)));
	fog *= smoothstep(0.0, 0.57, y) * (1.0 - smoothstep(425.0, 758.0, abs(p.x)));
	return fog * smoothstep(0.0, 0.65, growth) * (night ? 0.066 : 0.042);
}

// A single seed falls into the pond. The crown, roots and the first wave
// all use the same landing time, even when the run finishes immediately.
float seed_light(vec2 p) {
	float age = seconds - landing;
	float h = 1.0 - pow(min(seconds / landing, 1.0), 2.0);
	vec2 q = p - vec2(44.0 * h * sin(5.4 * h), -392.0 * h);
	float above = max(0.0, -q.y);
	float path = h + above / 392.0;
	float bend = p.x - 44.0 * path * sin(5.4 * path);
	float curl = 22.0 * sin(above * 0.037) * smoothstep(0.0, 64.0, above);
	float tail = (bell(bend * 0.24) + 0.68 * bell((abs(bend) - abs(curl)) * 0.65)) * step(q.y, 0.0);
	tail *= bell(above / 88.0) * (1.0 - smoothstep(0.0, 0.13, age));
	float drop = star(q * vec2(0.86, 0.48)) * (1.0 - smoothstep(0.0, 0.24, age));
	float strike = bell(age / 0.13) * exp2(-abs(p.x) * 0.013 - abs(p.y) * 0.079);
	return 0.75 * tail + 1.25 * drop + 2.3 * strike;
}

void fragment() {
	vec2 p = UV * vec2(1600.0, 1000.0) - vec2(800.0, 812.0);
	vec2 center = p + vec2(0.0, 374.0);
	float d = length(center);
	float a = atan(center.x, center.y + 0.001);
	float reveal = smoothstep(0.05, 0.88, growth - 0.09 * abs(a));
	float segment = 0.34 + 0.33 * cos(3.0 * a + seconds * 0.16);
	float orbit = ring(d, 362.0, 0.18) * (0.28 + 0.48 * segment);
	orbit += ring(d, 369.0, 0.1) * smoothstep(0.29, 0.63, segment) * 0.37;
	orbit += ring(d, 354.0, 0.02) * smoothstep(0.88, 1.0, cos(180.0 * a)) * 0.47;
	orbit += ring(d, 362.0, 1.8) * pow(max(0.0, cos(a * 4.0 + seconds * 0.67)), 48.0) * 0.65;
	float complete = smoothstep(0.13, 1.0, finish);
	orbit *= reveal * smoothstep(0.0, 90.0, -p.y);
	orbit += ring(d, 362.0 + 190.0 * complete, 0.4) * sin(complete * PI) * 0.51;
	orbit *= 1.0 - smoothstep(2.50, 3.24, finish);
	vec2 m = (p - moon_center()) * vec2(aspect_scale, 1.0) * moon_scale();
	vec4 moon = moonlight(m, complete);
	if (finish > 3.04) {
		// The bird meets its own reflection in the gold leaf. A wave leaves the rim.
		float t = finish - 3.04;
		float r = length(m);
		float arrival = bell((t - 0.44) * 5.4);
		float rays = pow(0.5 + 0.5 * cos(14.0 * atan(m.x, m.y + 0.001) + 0.78 * t), 9.0);
		float glow = arrival * (0.88 + rays) * exp2(-dot(m, m) * 0.000045);
		glow += ring(r, 70.0 + 284.0 * t * t, 0.7) * 0.62 * arrival;
		moon.rgb = mix(moon.rgb, gold(1.0), min(1.0, glow));
		moon.a += glow;
	}
	moon.a *= smoothstep(0.10, 0.73, growth);
	if (seconds < landing + 0.56 && abs(p.x) < 532.0) {
		float seed = seed_light(p);
		moon.rgb = mix(moon.rgb, gold(0.99), min(1.0, 2.7 * seed));
		moon.a += seed;
	}
	vec3 ink = mix(gold(0.77), moon.rgb, step(0.01, moon.a));
	float alpha = min(1.0, moon.a + orbit);
	if (p.y < 0.0 && p.y > -260.0) {
		float fog = vapor(p) * (1.0 - alpha);
		vec3 mist = mix(jade(0.79), gold(0.83), smoothstep(130.0, 625.0, p.x));
		ink = mix(ink, mist, fog / max(0.001, alpha + fog));
		alpha += fog;
	}
	COLOR = vec4(ink, alpha);
}
