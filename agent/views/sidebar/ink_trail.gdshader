shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/ink_brush.gdshaderinc"

uniform vec2 rect_size;
uniform vec2 center;
uniform vec2 motion;
uniform vec2 drift;
uniform float reach = 1.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// The fresh edge follows the hand. Farther back the water carries the old
// direction, so an abrupt turn rolls the tips of the two strokes inwards.
vec4 wash_ink(vec2 p, vec2 extent, float outside, float px) {
	float speed = max(length(motion), length(drift));
	float t = outside / reach;
	if (t >= 1.0) {
		return vec4(0.0);
	}
	vec2 drag = mix(motion, drift, smoothstep(0.0, 0.74, t));
	vec2 along = drag / max(0.035, length(drag));
	vec2 normal = normalize(max(vec2(0.0001), abs(p) - extent + radius * px)) * sign(p);
	float weight = -dot(along, normal);
	if (weight <= 0.001) {
		return vec4(0.0);
	}
	vec2 from = p + along * outside;
	vec2 gaps = extent - abs(from);
	// Split the pull across the adjoining edges of each rounded corner.
	float vertical = smoothstep(0.13, 0.87, -along.y * normal.y / weight);
	float x = mix(gaps.y, gaps.x, vertical);
	vec2 halves = smoothstep(-vec2(0.92, 0.25), vec2(0.92, 0.25), from);
	float side = 2.0 * mix(halves.y, halves.x, vertical) - 1.0;

	// The side nearest the grip carries a little more ink.
	float seed = 1.54 * side + origin * 4.3;
	float phase_tip = seed + seconds * 2.1;
	float bias = 0.19 * sin(phase_tip * 0.8) + 0.36 * side * (origin - 0.5);
	float u = t * (1.08 - bias);
	float curl = sin(phase_tip - 6.2 * u);
	float spine = 0.27 + 0.049 * side - 0.113 * u + (0.072 + 0.134 * u) * curl;
	float d = x - spine;
	float wet = pigment(vec2(4.7 * (x - 0.53 * spine) + seed, t * 6.1 - seconds * 2.16));
	float fiber = noise_ink(vec2(d * 21.0, t * 9.4 - seconds * 2.1));
	float taper = 1.0 - smoothstep(0.08, 0.93, u);
	float dist = abs(d + 0.18 * (wet - 0.5));
	float width = (0.33 + 0.46 * wet) * taper + 0.024;
	float plume = 1.0 - smoothstep(width * 0.18, width, dist);
	float core = 1.0 - smoothstep(0.02, 0.16 * taper + 0.025, dist);

	// Dilute the middle, retaining a ragged wet edge and a few fine bristles.
	float swell = 0.5 + 0.5 * sin(3.2 * x + 0.93 * seconds + seed);
	float pool = (0.042 + 0.123 * wet) * (0.72 + 0.47 * swell);
	pool += 0.38 * exp(-abs(x - 0.83 + 0.14 * curl) * 2.3) * (wet + 0.27) * (0.52 + swell * 0.57);
	float fringe = 1.0 - smoothstep(pool - 0.066, pool + 0.045, t);
	float glaze = 1.0 - smoothstep(0.0, 0.046, abs(t - pool));
	float foil = d + 0.062 * sin(6.3 * u + seed) + 0.046 * (wet - 0.5);
	float glint = 1.0 - smoothstep(0.0, 0.019 + px, abs(foil));
	glint *= (0.45 + 0.54 * smoothstep(0.15, 0.65, fiber)) * (1.0 - smoothstep(0.36, 0.91, u));
	float ink = (0.18 + 0.44 * wet) * fringe + 0.15 * glaze;
	ink += (plume * (0.25 + 0.43 * wet) + 0.31 * core) * sqrt(taper) + glint * 0.52;
	ink *= 0.84 + 0.24 * fiber;

	// A pair of small droplets draws out of the wash and dissolves.
	float age = fract(seconds * 0.75 + 0.238 * side);
	vec2 q = vec2(x - 0.58 - 0.17 * sin(phase_tip + age), t - 0.24 - 0.59 * age);
	q.x += 0.15 * q.y;
	float bead = 1.0 - smoothstep(0.009, 0.037 + px, length(q));
	bead += 1.0 - smoothstep(0.0, 0.026 + px, length(q + vec2(0.066, -0.075)));
	ink += bead * 0.84 * sin(age * PI) * smoothstep(0.10, 0.49, speed) * vertical;
	float strength = smoothstep(0.012, 0.13, length(drag)) * (0.76 + 0.24 * speed);
	vec3 color = mix(mineral.rgb, accent.rgb, wet) * (night ? 0.92 : 0.68);
	color = mix(color, night ? accent.rgb : color * 0.42, 0.63 * core);
	color = mix(color, starlight.rgb, min(1.0, glint + 0.10 * glaze));
	return vec4(color, min(0.94, ink) * weight * strength * (1.0 - smoothstep(0.83, 1.0, t)));
}

void fragment() {
	float px = 1.0 / max(1.0, rect_size.y);
	vec2 p = local - center;
	float outside = -paper_depth(p + 0.5 * rect_size, rect_size) * px;
	vec4 color = vec4(0.0);
	if (outside > 0.0) {
		color = wash_ink(p * px, rect_size * (px * 0.5), outside, px);
	}
	COLOR = vec4(color.rgb, color.a * COLOR.a);
}
