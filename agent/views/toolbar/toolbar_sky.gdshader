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

// The light slides on a world-space curve. Only the stretch under the
// pointer bends, so moving the mouse never translates the whole sky.
float ribbon_height(float x, float cycle) {
	return 0.096 * sin(1.56 * x - cycle * 9.0) + 0.041 * sin(2.3 * x + cycle * 13.0);
}

// Scale the panorama by row height so resizing reveals more of the horizon.
vec3 panorama(vec3 base, vec2 p, float span, float px, vec3 tint, vec3 gold) {
	float cycle = TAU * (TIME / 180.0);
	float drift = sin(14.0 * cycle);
	float detail = smoothstep(1.15, 3.6, span);
	float glint_x = min(0.088 * span, 1.56) * (0.32 + 0.86 * sin(cycle * 8.0));
	glint_x *= 1.0 - 0.86 * steering.z;
	glint_x += steering.x * clamp((span - 1.35) * 0.32, 0.0, 3.8);
	float lift = 0.115 * steering.y + 0.045 * steering.z + 0.048 * sin(PI * pulse.y);
	float dx = p.x - glint_x;
	float bend = exp(-dx * dx * 0.65);
	float path = (0.127 + 0.83 * ribbon_height(p.x, cycle)) * detail;
	// Keep the star clear of the peaks and the top edge, even during a click.
	path += lift * bend * (lift > 0.0 ? 1.0 - smoothstep(0.09, 0.27, path) : smoothstep(-0.02, 0.09, path));
	vec2 q = vec2(dx, p.y - path);
	float glow = exp(-1.9 * length(q * vec2(0.42, 1.0)));
	float haze = exp(-3.8 * abs(p.y + 0.16));
	vec3 pale = mix(tint, vec3(1.0), 0.65);
	vec3 c = mix(base, tint, 0.12 * haze + 0.078 * glow);
	c = mix(c, night ? pale : vec3(1.0), 0.23 * haze + 0.18 * glow);

	float dust = sky_dust(p, cycle, px);
	c = mix(c, night ? pale : tint, dust * (night ? 0.84 : 0.32));

	// A low veil of light travels between the sky and the distant peaks.
	float veil = p.y + 0.09 - 0.048 * sin(2.2 * p.x - cycle * 7.0);
	float shaft = 0.5 + 0.5 * cos(p.x * 2.1 - p.y * 3.2 - cycle * 6.0);
	c = mix(c, night ? pale : vec3(1.0), exp(-abs(veil) * 9.0) * (0.08 + 0.22 * shaft));
	float arc = p.y - 0.10 - 0.14 * sin(1.15 * p.x - 0.5 + 0.14 * drift + 0.34 * sin(p.x * 0.94));
	float shimmer = pow(0.5 + 0.5 * cos(1.64 * p.x - 16.0 * cycle), 5.0);
	c = mix(c, tint, (0.25 + 0.35 * shimmer) * sky_stroke(arc, px));
	c = mix(c, tint, 0.14 * exp(-abs(arc) * 18.0));

	if (p.y < 0.12) {
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			float x = p.x * (1.20 - 0.16 * k) + 1.3 * k + 0.26 * sin(p.x * 1.37 - k);
			float y = -0.177 - 0.105 * k + mountain_profile(x) * (0.72 + 0.15 * k);
			y += 0.046 * sin(1.15 * x - 0.83);
			float sun = 0.5 + 0.5 * sin(3.1 * x - 11.0 * cycle);
			c = sky_ridge(c, base, tint, p.y - y, 1.0 - 0.5 * k, sun, px);
		}
	}
	c = mix(base, c, 0.08 + 0.92 * detail);
	float tail = exp(-abs(dx) * (dx < 0.0 ? 0.24 - 0.09 * steering.z : 0.84));
	c = mix(c, gold, tail * (0.78 * sky_stroke(q.y, px) + 0.19 * exp(-abs(q.y) * 23.0)));
	return trail_glint(c, q, 0.162 + 0.016 * drift + 0.028 * steering.z);
}

void fragment() {
	vec2 size = 1.0 / fwidth(UV);
	float px = 1.0 / size.y;
	vec2 pos = size * UV;
	float bottom = size.y - pos.y;
	vec3 tint = mix(accent.rgb, mineral.rgb, 0.56);
	vec3 gold = sky_gold();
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
