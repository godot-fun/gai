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

// Coordinates are in button heights so the stars and ridges keep their proportions.
vec3 sky(vec2 q, vec3 color, float px, float inset) {
	float pulse = sin(phase * 33.0);
	float drift = 0.72 * sin(phase * 27.0) + 0.28 * sin(phase * 49.0);
	vec3 gold = sky_gold();
	vec3 pearl = vec3(1.0, 0.97, 0.84);
	vec2 p = q - vec2(0.04 * hover - 0.12, 0.018 * hover + 0.06);
	vec3 light = mix(mix(base.rgb, mineral.rgb, 0.5), pearl, 0.48);
	float halo = exp(-length(p * vec2(0.65, 1.0)) * 2.5);
	// A soft crest crosses only the exposed sky, never the translated label.
	float gust = wind_at(0.65 * smoothstep(-1.5, 0.84, q.x));
	float wind = sky_wind(q - vec2(0.22, 0.055) * gust) * (1.0 + 0.44 * hover + 0.46 * gust);
	if (night) {
		color += mix(mineral.rgb, light, 0.4) * wind * 0.32;
		color = mix(color, light, 0.21 * halo);
		color = mix(color, pearl, sky_dust(q, phase, px));
	} else {
		color = mix(color, pearl, 0.10 + 0.46 * halo);
		color = mix(color, vec3(1.0), wind * 0.56);
	}

	// The moving glint follows the same parabola that draws the gold thread.
	float a = 0.28 + 0.045 * hover + sin(phase * 18.0) * 0.043;
	p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;
	p.y += 0.028 * hover - 0.026 * sin(phase * 23.0 - p.x * 3.0);
	float arc = p.y - 0.225 + 0.226 * p.x * p.x;
	float lower = p.y - 0.12 - p.x * 0.17 + 0.08 * p.x * p.x;
	float x = mix(-0.64 + 0.16 * drift, inset * 0.46 + 0.085 * drift, hover);
	float thread = exp(-abs(p.x - x) * 4.4);
	color = mix(color, gold, (0.60 + 0.34 * thread) * sky_stroke(arc, px));
	color = mix(color, gold, 0.16 * thread * exp(-abs(arc) * 23.0));
	float streak = pow(0.5 + 0.5 * cos(4.8 * p.x - 37.0 * phase), 6.0);
	color = mix(color, mineral.rgb, (0.42 + 0.35 * streak) * sky_stroke(lower, px));
	color = mix(color, mineral.rgb, 0.16 * exp(-abs(lower) * 18.0));
	// Stretch the reflection along the curve, leaving the full star to the toolbar.
	vec2 reflection = vec2(0.52 * (p.x - x), 2.4 * arc);
	color = trail_glint(color, reflection, 0.12 + 0.012 * pulse + 0.022 * hover);

	// Keep the near bank deep and backlight the far ridge with the moving sky.
	vec3 foothill = night ? base.rgb * 0.16 + vec3(0.01, 0.025, 0.05) : mix(light, vec3(1.0), 0.72);
	if (q.y < 0.30) {
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			float offset = 0.032 * sin(phase * (6.0 + k)) + 0.024 * gust + 0.04 * hover;
			float u = q.x * (1.48 - 0.15 * k) + 1.3 * k + offset * (1.0 + k);
			float ridge = -0.095 - 0.135 * k + 0.12 * q.x + mountain_profile(u) * (0.72 + 0.17 * k);
			float sheen = 0.5 + 0.5 * sin(3.1 * u - 11.0 * phase + hover);
			color = sky_ridge(color, foothill, mineral.rgb, q.y - ridge, 1.0 - 0.5 * k, sheen, px);
		}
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
	vec3 horizon = night ? deep : mix(vec3(1.0), mineral.rgb, 0.28);
	vec3 c = mix(start, horizon, smoothstep(0.22, 1.0, x) * 0.89);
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
		// Leave the full label clear of the moving glint at the narrowest split.
		float inset = mix(0.64, 1.0, smoothstep(3.9, 5.0, aspect));
		vec2 q = vec2((UV.x - 1.0) * aspect + inset, 0.54 - UV.y);
		c = mix(c, sky(q, c, px, inset), smoothstep(0.47, 0.70, x) * reveal);
	}
	// A broad wash travels around the label without crossing its ink.
	float edge_light = smoothstep(0.24, 0.50, abs(UV.y - 0.5));
	float sweep = decorated ? 0.5 + 0.5 * sin(x * 8.0 + UV.y * 2.1 - phase * 27.0) : 0.0;
	c = mix(c, mineral.rgb, edge_light * (1.0 - reveal) * sweep * (0.16 + 0.085 * hover));
	c += (hash(floor(UV * rect_size)) - 0.5) * 0.024;
	float rim = smoothstep(-1.4, -0.33, d);
	vec3 ink = vec3(night ? 1.0 : 0.0);
	c = mix(c, mix(tint, ink, 0.41), rim * 0.71);
	c = mix(c, sky_gold(), 0.66 * rim * pow(sweep, 9.0));
	if (pressed) {
		c = mix(c, ink, 0.09);
	}
	COLOR = vec4(c, (1.0 - smoothstep(-1.0, 0.0, d)) * COLOR.a);
}
