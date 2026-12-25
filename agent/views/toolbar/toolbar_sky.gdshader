shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"

uniform vec4 surface : source_color;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float rim_width;
uniform vec2 opening;
uniform vec2 hover;
uniform vec2 pulse = vec2(0.0, 1.0);
uniform vec3 steering;

float stroke(float d, float px) {
	return 1.0 - smoothstep(0.0, px, abs(d));
}

float edge(vec2 p, vec2 a, vec2 b) {
	vec2 v = normalize(b - a);
	return dot(p - a, vec2(-v.y, v.x));
}

// The folded glider and the last point of its wake share the same moving origin.
vec3 glider(vec3 sky, vec2 p, float px, vec3 tint) {
	vec2 tip = vec2(0.23, 0.145);
	vec2 upper = vec2(-0.24, 0.025);
	vec2 crease = vec2(-0.067, -0.046);
	vec2 tail = vec2(-0.057, -0.16);
	vec2 lower = vec2(0.063, -0.142);
	float wing = max(edge(p, upper, tip), max(edge(p, tip, crease), edge(p, crease, upper)));
	float fold = max(edge(p, crease, tip), max(edge(p, tip, tail), edge(p, tail, crease)));
	float fin = max(edge(p, crease, tip), max(edge(p, tip, lower), edge(p, lower, crease)));
	float body = min(wing, min(fold, fin));
	vec3 silk = night ? mix(tint, vec3(1.0), 0.93) : tint * 0.49;
	vec3 paper = mix(tint * 0.32, mix(silk, tint, 0.68), 1.0 - smoothstep(-px, px, fin));
	paper = mix(paper, silk, 1.0 - smoothstep(-px, px, wing));
	sky = mix(sky, tint, 0.18 * exp(-length(p) * 10.0));
	return mix(sky, paper, 1.0 - smoothstep(-px, px, body));
}

// The sky is in button-row heights. Increasing the gap reveals more landscape
// without stretching the wings, mountain slopes or individual points of light.
vec3 panorama(vec3 base, vec2 p, float span, float px, vec3 tint, vec3 gold) {
	float t = TIME;
	float drift = sin(0.49 * t);
	// A narrow slot has room for the glider and its wake. Bring in the rest of
	// the landscape only when it can fade naturally into the toolbar.
	float detail = smoothstep(1.15, 3.6, span);
	float plane_x = min(0.095 * span, 1.32) * (0.65 + 0.76 * sin(t * 0.32));
	float plane_y = mix(0.01, 0.12, detail) + 0.034 * drift + 0.024 * sin(1.24 * t);
	// Leave a margin at the ends of a narrow opening so the nose never meets a control.
	plane_x *= 1.0 - 0.86 * steering.z;
	plane_x += steering.x * clamp((span - 1.35) * 0.32, 0.0, 3.8);
	plane_y = min(0.275, plane_y + 0.114 * steering.y + 0.042 * steering.z + 0.048 * sin(PI * pulse.y));
	vec2 q = p - vec2(plane_x, plane_y);
	float glow = exp(-1.9 * length(q * vec2(0.42, 1.0)));
	float haze = exp(-3.8 * abs(p.y + 0.16));
	vec3 pale = mix(tint, vec3(1.0), 0.65);
	vec3 c = mix(base, tint, 0.12 * haze + 0.078 * glow);
	c = mix(c, night ? pale : vec3(1.0), 0.23 * haze + 0.18 * glow);

	// Two banks of translucent ink with a broken gilt edge.
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float x = p.x + 1.3 * k + 0.28 * sin(p.x * 1.37 - k);
		float y = -0.245 - 0.095 * k + 0.095 * sin(2.5 * x - 1.5) + 0.036 * sin(6.7 * x + 1.1);
		y += 0.017 * sin(14.4 * x) + 0.009 * sin(32.3 * x + 1.3);
		y += (0.06 - 0.04 * k) * sin(1.15 * x - 0.83);
		float d = p.y - y;
		float light = 0.5 + 0.5 * sin(3.1 * x - 0.58 * t);
		vec3 slope = mix(base, tint, (0.32 - 0.08 * k) * exp(4.3 * min(d, 0.0)));
		c = mix(c, slope, 1.0 - smoothstep(-px, px, d));
		c = mix(c, mix(tint, gold, light), stroke(d, px) * (0.20 + 0.36 * light));
	}

	vec2 cell = p * vec2(4.8, 5.2);
	float seed = hash(floor(cell));
	vec2 dot_pos = fract(cell) - 0.16 - 0.68 * vec2(seed, hash(floor(cell) + 3.0));
	float dust = stroke(length(dot_pos), px * 5.4) * smoothstep(0.55, 1.0, seed);
	c = mix(c, night ? pale : tint, dust * (0.62 + 0.28 * sin(1.52 * t + seed * TAU)));

	float x = q.x + 0.09;
	float wind = 1.64 * x - 0.55 * t;
	float path = 0.105 * sin(1.80 * x) + 0.056 * (sin(wind) - sin(-0.55 * t));
	float wake = q.y + 0.033 - path;
	float tail = (1.0 - smoothstep(-0.04, 0.025, x)) * exp((0.19 - 0.09 * steering.z) * min(x, 0.0));
	float arc = p.y - 0.07 - 0.135 * sin(1.15 * p.x - 0.5 + 0.14 * drift + 0.34 * sin(p.x * 0.94));
	float shimmer = pow(0.5 + 0.5 * cos(wind), 5.0);
	c = mix(c, tint, (0.24 + 0.33 * shimmer) * stroke(arc, px));
	c = mix(c, tint, 0.16 * exp(-abs(arc) * 18.0));
	c = mix(base, c, 0.08 + 0.92 * detail);
	c = mix(c, gold, tail * (0.78 * stroke(wake, px) + 0.19 * exp(-abs(wake) * 23.0)));
	vec2 spark = vec2(p.x - min(0.25 * span, 2.36) * sin(0.42 * t + 1.9), arc);
	float glint = detail * smoothstep(0.30, 0.72, abs(spark.x - q.x));
	c = mix(c, gold, glint * 0.34 * exp(-length(spark) * 17.0));
	c = mix(c, night ? vec3(1.0, 0.97, 0.84) : gold, glint * star(spark, 0.091 + 0.017 * drift));
	float bank = 0.11 * sin(0.83 * t) - 0.29 * steering.y;
	q = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * q;
	if (abs(q.x) < 0.48 && abs(q.y) < 0.39) {
		c = glider(c, q, px, tint);
	}
	return c;
}

void fragment() {
	vec2 size = 1.0 / fwidth(UV);
	float px = 1.0 / size.y;
	vec2 pos = size * UV;
	float bottom = size.y - pos.y;
	vec3 tint = mix(accent.rgb, mineral.rgb, 0.56);
	vec3 gold = night ? vec3(1.0, 0.83, 0.52) : vec3(0.81, 0.42, 0.12);
	float wash = exp(-pos.x * px * 0.45);
	vec3 c = mix(surface.rgb, tint, 0.022 + 0.080 * wash + 0.028 * UV.y * UV.y);

	float span = (opening.y - opening.x) * px;
	vec2 p = vec2((pos.x - 0.5 * (opening.x + opening.y)) * px, 0.5 - UV.y);
	float reveal = smoothstep(0.0, clamp(0.24 * span, 0.4, 2.6), 0.5 * span - abs(p.x));
	reveal *= smoothstep(0.70, 1.22, span) * (1.0 - 0.84 * smoothstep(3.2, 10.0, abs(p.x)));
	if (reveal > 0.0) {
		c = mix(c, panorama(c, p, span, px, tint, gold), reveal);
	}

	// One pool of light changes targets. A press sends a short wave along the rim.
	float dx = (pos.x - hover.x) * px;
	float spot = hover.y * exp(-dx * dx * 3.3);
	float wave = abs(abs(pos.x - pulse.x) * px - 3.9 * pulse.y);
	float flash = (1.0 - pulse.y) * exp(-wave * 4.6);
	c = mix(c, accent.rgb, spot * (0.04 + 0.23 * exp(-bottom * px * 7.5)));
	c = mix(c, gold, flash * 0.44 * exp(-bottom * px * 12.0));
	c += (hash(floor(pos)) - 0.5) * 0.010;
	if (bottom < rim_width) {
		c = mix(c, mix(tint, gold, flash), min(1.0, 0.16 + 0.15 * wash + 0.68 * spot + 0.85 * flash));
	}
	COLOR = vec4(c, 1.0);
}
