shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"
#include "res://agent/views/sidebar/valley_wind.gdshaderinc"

uniform vec2 rect_size;
uniform float radius;
uniform float label_end;
uniform vec4 base : source_color;
uniform vec4 mineral : source_color;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform bool pressed = false;
uniform bool decorated = true;

float line_coverage(float d, float px) {
	return 1.0 - smoothstep(0.0, px, abs(d));
}

// Coordinates are in button heights so the sun and moon keep their proportions.
vec3 sky(vec2 q, vec3 color, float px) {
	float pulse = sin(phase * 33.0);
	float drift = 0.72 * sin(phase * 27.0) + 0.28 * sin(phase * 49.0);
	vec3 gold = vec3(1.0, 0.83, 0.55);
	vec3 pearl = vec3(1.0, 0.97, 0.84);
	vec2 p = q - vec2(0.04 * hover - 0.12, 0.018 * hover + 0.06);
	vec2 body = night ? p - vec2(0.026, 0.034) : p;
	body -= vec2(0.048 * sin(phase * 12.0), 0.029 * sin(phase * 21.0));
	float body_radius = (night ? 0.24 : 0.205) - hover * 0.014;
	float r = length(body);
	vec3 light = mix(mix(base.rgb, mineral.rgb, 0.5), pearl, 0.48);
	float halo = 0.58 + 0.10 * hover + pulse * (0.084 + 0.05 * hover);
	// A soft crest crosses only the exposed sky, never the translated label.
	float gust = wind_at(0.65 * smoothstep(-1.5, 0.84, q.x));
	float wind = sky_wind(q - vec2(0.22, 0.055) * gust) * (1.0 + 0.44 * hover + 0.46 * gust);
	if (night) {
		color += mix(mineral.rgb, light, 0.4) * wind * 0.32;
		color = mix(color, light * halo, 0.62 * exp(-r * 3.0));
		vec2 tile = q * vec2(5.0, 6.0);
		float h = hash(floor(tile));
		vec2 at = (fract(tile) - vec2(0.34 + h * 0.31, 0.16 + 0.61 * hash(floor(tile) - 3.3))) / 5.0;
		float twinkle = sin(phase * floor(24.0 + 40.0 * h) + TAU * hash(floor(tile) + 2.7));
		float ray = smoothstep(0.54, 0.94, h) * line_coverage(length(at), 1.25 * px);
		color += light * ray * (1.0 + (0.31 + 0.18 * hover) * twinkle);
		color += gold * star(q - vec2(0.54, 0.18), 0.058 + 0.021 * sin(phase * 42.0 + 1.2));
	} else {
		color = mix(mix(color, light, 0.48), pearl, 0.10 + halo * exp(-r * 1.65));
		color = mix(color, vec3(1.0), wind * 0.56);
		color += gold * 0.22 * exp(-abs(r - body_radius) * 8.0);
	}

	// The moving glint follows the same parabola that draws the gold thread.
	float a = 0.28 + 0.045 * hover + sin(phase * 18.0) * 0.043;
	p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;
	p.y += 0.028 * hover - 0.026 * sin(phase * 23.0 - p.x * 3.0);
	float arc = p.y - 0.225 + 0.226 * p.x * p.x;
	float lower = p.y - 0.12 - p.x * 0.17 + 0.08 * p.x * p.x;
	float x = -0.64 + hover * 1.04 + drift * (0.185 + 0.045 * hover);
	float thread = exp(-abs(p.x - x) * 4.4);
	vec3 trails = mix(color, gold, (0.68 + 0.30 * thread) * line_coverage(arc, px));
	float streak = pow(0.5 + 0.5 * cos(4.8 * p.x - 37.0 * phase), 6.0);
	trails = mix(trails, gold, (0.35 + 0.55 * streak) * line_coverage(lower, px));
	trails += pearl * streak * 0.44 * exp(-abs(lower) * 36.0);
	vec2 comet = p - vec2(x, 0.225 - 0.226 * x * x);
	float flare = 1.0 + pulse * 0.12 + 0.18 * hover;
	trails += pearl * (1.86 * star(comet, 0.102 * flare) + 0.66 * flare * exp(-length(comet) * 27.0));
	color = sun_or_moon(color, trails, body / body_radius, px / body_radius);

	// Nearer ridges move faster. The valley leaves room for the crescent's tips.
	float valley = exp(-body.x * body.x * 10.0);
	for (int i = 0; i < 6; i++) {
		float t = float(i) / 5.0;
		float flow = phase * (10.0 + 2.0 * float(i)) + gust * (0.26 + 0.26 * t);
		float wave = sin(q.x * 3.5 + t * 6.0 - flow);
		float crest = sin(q.x * 3.3 + t * 4.2 - 0.9 + 0.64 * hover);
		float height = 0.12 * crest + (0.068 + 0.043 * hover) * wave;
		float ridge = height + 0.12 * q.x - 0.11 - 0.44 * t;
		ridge += 0.034 * gust * (1.0 - 0.55 * t);
		ridge -= 0.083 * valley * smoothstep(-0.27, -0.04, ridge);
		float y = q.y - ridge;
		vec3 fold = mix(mix(light, base.rgb, 0.39), mineral.rgb * 0.26, t + 0.28 * cos(q.x * 2.65 - 0.6 * t));
		fold = mix(fold, mineral.rgb * 0.71, 0.20) * (1.0 + 0.19 * sin(q.x * 4.7 + t * 0.98 - flow));
		color = mix(color, fold * max(0.1, 1.0 + y * 1.92), 1.0 - smoothstep(-px, px, y));
		float sheen = 0.42 + 0.11 * gust + 0.33 * cos(q.x * 5.0 + hover * 1.4 + wave * 0.55 - flow);
		color = mix(color, gold, (sheen + 0.14 * hover) * line_coverage(y, px));
	}
	return color;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = abs((UV - 0.5) * rect_size) - half_size + radius;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - radius;
	float px = 1.0 / max(rect_size.y, 1.0);
	float aspect = rect_size.x * px;
	float x = 1.0 - (1.0 - UV.x) * max(1.0, aspect / 5.7);
	vec3 tint = mix(base.rgb, mineral.rgb, 0.38);
	vec3 deep = tint * 0.26 + vec3(0.025, 0.05, 0.09);
	vec3 start = night ? mix(deep * 0.67, tint, 0.075 + 0.07 * hover) : mix(tint, vec3(1.0), 0.70 - hover * 0.07);
	vec3 c = mix(start, deep, smoothstep(0.22, 1.0, x) * 0.89);
	if (night) {
		c = mix(c, tint, (0.091 + 0.14 * hover) * exp(-length(UV * vec2(2.0, 0.76))));
	}
	c = mix(c, tint, 0.17 * smoothstep(0.27, 0.7, x));
	// Keep the landscape to the right of the actual translated text.
	float gap = (UV.x * rect_size.x - label_end) * px;
	float reveal = smoothstep(0.0, 0.38, gap * (1.0 + max(0.0, UV.y - 0.66) * 2.0));
	c = mix(start, c, 0.32 + 0.68 * smoothstep(-0.08, 0.65, gap + 0.43 * (UV.y - 0.5)));
	c += 0.068 * (0.83 - UV.y);
	if (decorated && x > 0.47 && reveal > 0.0) {
		// Leave the full label clear of the moving star at the narrowest split.
		float inset = mix(0.64, 1.0, smoothstep(3.9, 5.0, aspect));
		vec2 q = vec2((UV.x - 1.0) * aspect + inset, 0.54 - UV.y);
		c = mix(c, sky(q, c, px), smoothstep(0.47, 0.70, x) * reveal);
	}
	// A broad wash travels around the label without crossing its ink.
	float edge_light = smoothstep(0.24, 0.50, abs(UV.y - 0.5));
	float sweep = decorated ? 0.5 + 0.5 * sin(x * 8.0 + UV.y * 2.1 - phase * 27.0) : 0.0;
	c = mix(c, mineral.rgb, edge_light * (1.0 - reveal) * sweep * (0.16 + 0.085 * hover));
	c += (hash(floor(UV * rect_size)) - 0.5) * 0.024;
	float rim = smoothstep(-1.4, -0.33, d);
	vec3 ink = vec3(night ? 1.0 : 0.0);
	c = mix(c, mix(tint, ink, 0.41), rim * 0.71);
	c = mix(c, vec3(1.0, 0.84, 0.53), 0.74 * rim * pow(sweep, 9.0));
	if (pressed) {
		c = mix(c, ink, 0.09);
	}
	COLOR = vec4(c, (1.0 - smoothstep(-1.0, 0.0, d)) * COLOR.a);
}
