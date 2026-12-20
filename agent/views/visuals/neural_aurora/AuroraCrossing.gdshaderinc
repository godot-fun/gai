#include "res://agent/views/visuals/neural_aurora/AuroraFigures.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraChords.gdshaderinc"

// Each grain has a stable address (h, phase) on a temporary structure between
// two silhouettes. A shared clock rotates the structure while grains join and leave.
vec2 bridge(float h, float phase, float time) {
	float a = TAU * h;
	float stripe = fract(phase * 7.0) - 0.5;
	float twist = (time - 0.5) * 4.31;
	if (gesture >= WAVE) {
		return chord(h, phase, twist);
	}
	if (alternate) {
		return figure(h, phase, twist);
	}
	float width = min(1.0, 0.72 * max(extent.x, extent.y));
	float tilt = -portrait_amount() * 0.5 * PI;
	vec3 p;
	if (gesture == HELIX) {
		bool rung = phase < 0.336;
		float x = (rung ? floor(h * 37.0 + 0.5) / 37.0 : h) - 0.5;
		float side = rung ? (phase / 0.168 - 1.0) : sign(phase - 0.668);
		float r = side * 0.163 + 0.025 * stripe;
		vec2 arc = axis(x * 15.0 - 2.4 * twist + next_act.z * TAU) * r;
		p = vec3(x * 1.435, arc.y + 0.071 * sin(x * 8.14 - twist), arc.x);
		tilt += -0.223 + 0.235 * twist;
	} else if (gesture == LEMNISCATE) {
		float angle = a + 0.45 * twist;
		vec2 normal = normalize(vec2(0.511 * cos(angle * 2.0), 0.517 * sin(angle)));
		vec2 filar = axis(angle * 5.0 + phase * TAU - twist) * (0.034 + 0.047 * stripe);
		p = vec3(0.559 * cos(angle), 0.232 * sin(angle * 2.0), 0.216 * sin(angle));
		p += vec3(normal * filar.x, filar.y);
		p.yz = turn(0.23 * sin(twist * 1.6)) * p.yz;
		tilt += 0.38 * twist;
	} else if (gesture == SNOWFLAKE) {
		float ray = floor(h * 6.0);
		float f = fract(h * 6.0);
		float side = sign(phase - 0.5);
		float arm = abs(phase - 0.5) * 2.0;
		vec2 point = vec2(0.038 + 0.398 * f, stripe * 0.013);
		if (arm > 0.26) {
			float tier = floor((arm - 0.26) * 5.39);
			float length_scale = tier == 0.0 ? 0.163 : 0.245 - tier * 0.054;
			point.x = 0.103 + 0.083 * tier + length_scale * 0.54 * f;
			point.y = length_scale * 0.86 * f + 0.012 * stripe;
			if (tier == 0.0) {
				point.x += 0.067 * sin(PI * f);
			} else if (fract(arm * 11.0) > 0.72) {
				float leaf = fract(f * 3.0);
				point.y -= leaf * 0.049 * (1.0 - 0.22 * tier);
				point.x += leaf * 0.03;
			}
			point.y *= side;
		}
		float angle = TAU * ray / 6.0 + 0.5 * PI + 0.83 * twist;
		return turn(angle) * point;
	} else {
		// Three inclined orbits, each with a dense knot of stars overtaking the others.
		float plane = floor(phase * 3.0);
		float local = fract(phase * 3.0);
		float r = 0.402 + 0.025 * stripe;
		float angle = a + twist;
		if (local < 0.236) {
			angle = (h - 0.5) * 0.23 + PI * plane + 2.76 * twist;
			r += 0.032 * sin(local * 41.0) * sin(h * PI);
		}
		p = vec3(axis(angle) * r, 0.0);
		p.yz = turn(1.239 + 0.128 * sin(plane * 3.4 + twist)) * p.yz;
		p.xy = turn(plane * PI / 3.0 + 0.5 * twist + 0.5 * PI) * p.xy;
		p.xz = turn(twist * 0.71) * p.xz;
		return p.xy / (1.0 - 0.62 * p.z);
	}
	p.x *= width;
	return turn(tilt) * p.xy / (1.0 - 0.68 * p.z);
}

// Both end points continue to move. No captured frames or per-particle state.
vec2 crossing(vec2 a, vec2 b, float h, float phase, float u, float time) {
	float flight = sin(PI * u);
	vec2 point = mix(a, b, u);
	if (gesture == WHIRL) {
		if (alternate) {
			float angle = TAU * floor(phase * path_order()) / path_order() + 1.15 * log(h + 0.017) - 4.31 * u;
			return mix(point, axis(angle) * (0.039 + 0.581 * h), flight);
		}
		// A real disk develops even between two sparse landscapes. Stable arm
		// coordinates keep the vortex legible while the inner arms wind faster.
		float radius = 0.061 + 0.696 * pow(h, 0.916);
		float forks = 2.0 + mod(path_order(), 4.0);
		float ray = phase * forks;
		float spread = fract(ray) - 0.5;
		float direction = act.z < 0.5 ? -1.0 : 1.0;
		float angle = TAU * floor(ray) / forks + direction * (3.16 * u + log(radius) * (1.51 + 1.17 * act.z));
		angle += (0.381 + 0.141 * sin(radius * 39.1)) * spread + 0.087 * sin(19.46 * h - 4.91 * time);
		vec2 orbit = axis(angle) * radius;
		orbit.y *= 0.63 + 0.27 * next_act.z;
		float tilt = 0.691 * (next_act.z - 0.5) + 1.57 * portrait_amount();
		return mix(point, turn(tilt) * orbit, smoothstep(0.096, 0.929, flight));
	}
	float capture = smoothstep(0.02, 0.324, u) * (1.0 - smoothstep(0.676, 0.98, u));
	if (gesture == RUSH) {
		float dist = (0.069 + 1.58 * h * h) * (0.12 + 3.21 * u * u);
		float angle = phase * TAU + 0.06 * u;
		if (alternate) {
			angle = floor(phase * path_order()) * TAU / path_order() + 3.4 * u + 0.16 * sin(6.1 * h);
			dist = 0.069 + 1.49 * h * h * (1.076 - 0.86 * u);
		}
		return mix(point, axis(angle) * dist, capture);
	}
	return mix(point, bridge(h, phase, time), capture);
}
