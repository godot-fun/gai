shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"

uniform vec2 rect_size;
uniform float radius;
uniform float label_end;
uniform float action;
uniform bool hovered;
uniform bool decorated = true;
uniform vec4 surface : source_color;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float arrival : hint_range(0.0, 1.0) = 1.0;

// Clockwise distance from the left midpoint. The round corners contribute their
// arc length, so the light crosses the short ends at the same speed as the top.
float perimeter(vec2 p, vec2 straight) {
	vec2 q = abs(p) - straight;
	float quarter = straight.x + straight.y + radius * PI * 0.5;
	float s = q.y > q.x ? abs(p.x) : quarter - abs(p.y);
	if (min(q.x, q.y) > 0.0) {
		s = straight.x + radius * atan(q.x, q.y);
	}
	s = p.y > 0.0 ? 2.0 * quarter - s : s;
	return fract(0.25 + (p.x < 0.0 ? -s : s) / (4.0 * quarter));
}

// A tapered tail and a much shorter leading edge, with no seam on the left.
float beam(float path, float head) {
	float t = fract(path - head + 0.5) - 0.5;
	return smoothstep(-0.24, 0.0, t) * (1.0 - smoothstep(0.0, 0.075, t));
}

vec3 silk(vec3 paper, vec2 p, float px, vec3 tint, vec3 gold) {
	float drift = sin(phase * 15.0 + p.x * 1.6);
	float bend = sin(phase * 11.0 - p.x * 2.5);
	float curve = 0.28 + 0.23 * p.x + 0.12 * sin(2.1 * p.x - 0.7) + 0.05 * drift;
	float fold = 0.58 + 0.14 * p.x - 0.13 * sin(2.6 * p.x + 0.5) + 0.07 * bend;
	float a = p.y - curve;
	float b = p.y - fold;
	float gleam = 0.48 + 0.45 * cos(3.4 * p.x - 1.0 + 0.75 * drift);
	float halo = exp(-abs(a) * 6.0) + 0.62 * exp(-abs(b) * 8.0);
	vec3 color = mix(paper, tint, halo * (0.23 + 0.19 * gleam));
	float hair = 1.0 - smoothstep(0.0, px * 1.25, abs(a));
	float thread = 1.0 - smoothstep(0.0, px, abs(b));
	color = mix(color, gold, (0.28 + 0.53 * gleam) * hair + 0.27 * thread);
	return mix(color, gold, 0.30 * gleam * exp(-abs(a) * 30.0));
}

void fragment() {
	float px = 1.0 / max(1.0, rect_size.y);
	vec2 center = (UV - 0.5) * rect_size;
	vec2 straight = 0.5 * rect_size - radius;
	vec2 q = abs(center) - straight;
	float depth = radius - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
	float settle = decorated ? 1.0 - pow(1.0 - arrival, 3.0) : 1.0;
	vec3 tint = mix(accent.rgb, mineral.rgb, smoothstep(0.08, 0.92, UV.x));
	vec3 gold = night ? vec3(1.0, 0.89, 0.58) : vec3(0.88, 0.47, 0.09);
	float wash = 0.14 + 0.10 * (1.0 - UV.x) + 0.044 * (1.0 - UV.y);
	wash += hovered ? 0.018 : 0.0;
	// A pale accent can lighten the paper almost as much as the lettering.
	if (night) {
		wash *= 1.0 - 0.28 * smoothstep(0.67, 0.96, dot(tint, vec3(0.2126, 0.7152, 0.0722)));
	}
	vec3 color = mix(surface.rgb, tint, wash);

	// Reserve the title's true width and the slot for delete, unread or running.
	vec2 p = vec2((1.0 - UV.x) * rect_size.x * px, UV.y);
	float gap = (UV.x * rect_size.x - label_end) * px;
	if (action > 0.0) {
		gap = min(gap, p.x - action * px);
	}
	float free = smoothstep(0.0, 0.85, gap) * (1.0 - smoothstep(1.9, 3.8, p.x));
	if (decorated && free > 0.0) {
		p.y -= 0.21 * (1.0 - settle);
		color = mix(color, silk(color, p, px, tint, gold), free * settle);
	}
	color += (hash(floor(UV * rect_size)) - 0.5) * 0.014;

	// A pair of fronts draws the selection once, then hands off to a slow orbit.
	if (decorated && depth < radius) {
		float path = perimeter(center, straight);
		float head = 18.0 * phase / TAU; // One lap every ten seconds.
		float tail = beam(path, head);
		float secondary = beam(path, head + 0.5);
		float front = 2.0 * min(path, 1.0 - path);
		float sweep = exp(-abs(front - smoothstep(0.0, 0.88, arrival)) * 13.0);
		sweep *= smoothstep(0.0, 0.12, arrival) * (1.0 - smoothstep(0.70, 1.0, arrival));
		float orbit = smoothstep(0.45, 1.0, arrival);
		float current = (tail + 0.76 * secondary) * orbit;
		float energy = min(1.0, current + sweep);
		float focus = max(pow(tail, 3.0) * orbit, sweep);
		vec3 edge = mix(tint, gold, smoothstep(0.22, 0.78, focus));
		vec3 glint = night ? vec3(1.0, 0.99, 0.89) : vec3(1.0, 0.76, 0.20);
		edge = mix(edge, glint, 0.75 * pow(focus, 5.0));
		// Broaden just the moving highlights. The base outline and title stay still.
		float glow = (1.0 - smoothstep(0.0, radius, depth)) * exp(-max(depth, 0.0) * px * 10.5);
		color = mix(color, tint, 0.80 * glow * energy);
		float width = 0.021 * rect_size.y + (0.70 + 0.011 * rect_size.y) * energy;
		float rim = 1.0 - smoothstep(width - 0.5, width + 0.5, depth);
		color = mix(color, edge, rim * (0.28 + 0.72 * energy));
	}

	// Keep the marker inside the existing padding without displacing the label.
	vec2 pin = vec2(UV.x * rect_size.x * px - 0.041, max(0.0, abs(UV.y - 0.5) - (0.07 + 0.17 * settle)));
	float stroke = 1.0 - smoothstep(0.025 - 0.5 * px, 0.034 + 0.5 * px, length(pin));
	color = mix(color, accent.rgb, 0.44 * exp(-length(pin) * 13.0));
	color = mix(color, mix(accent.rgb, gold, 0.60 * (1.0 - UV.y)), stroke);
	COLOR = vec4(color, COLOR.a * smoothstep(-0.5, 0.5, depth));
}
