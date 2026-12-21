// Real page strokes lift towards the eye. The advancing edge outruns
// its anchor, then the broken bands shear into a common infall orbit.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D page_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec2 u_res;
uniform vec2 u_bh_uv;
uniform float u_shadow_r;
uniform vec4 u_glass;
#include "res://agent/views/visuals/event_horizon/eh_bend.gdshaderinc"
#include "res://agent/views/visuals/event_horizon/eh_ink.gdshaderinc"

varying vec2 here;
varying vec2 glyph_uv;
varying flat vec4 cell;
varying flat vec4 clock;
varying vec4 flight;

vec2 turn_ink(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Invert the continuous part of the sheet map. Discontinuous crack
// slip stays on the glass after the stroke has left it.
vec2 unbow(vec2 rest, vec2 extent) {
	vec2 uv = rest / u_res;
	vec2 guess = uv;
	for (int i = 0; i < 3; i++) {
		guess = uv - glass_bend(guess, extent) * u_glass.x / extent;
	}
	return guess * u_res;
}

void vertex() {
	int id = int(INSTANCE_CUSTOM.x + 0.5);
	clock = texelFetch(ink_data, ivec2(id, 1), 0);
	cell = texelFetch(ink_data, ivec2(id, 0), 0);
	float age = ink_age(clock);
	float variant = fract(clock.z + 27.17 * clock.x);
	float spark = UV.y;
	glyph_uv = VERTEX;
	vec2 pos = vec2(-2.0);
	flight = vec4(0.0);
	if (age > -0.11 && age < 1.09 && (spark < 0.5 || age > 0.10)) {
		float short_side = min(u_res.x, u_res.y);
		vec2 extent = u_res / short_side;
		vec2 hole = u_bh_uv * u_res;
		vec2 launch = texelFetch(ink_data, ivec2(id, 2), 0).xy;
		vec2 rest = launch + 0.5 * cell.zw;
		vec2 base = unbow(rest, extent);
		vec2 delta = base - hole;
		float distance_px = max(1.0, length(delta));
		vec2 ray = delta / distance_px;
		vec3 key = eh_hash33(vec3(UV.x + 3.7, variant * 73.0, clock.z * 173.0));
		if (spark < 0.5) {
			// Both neighbours evaluate the same jagged cut at a seam.
			float cut = sin(glyph_uv.x * 18.0 + glyph_uv.y * 53.0 + variant * 17.0);
			glyph_uv.y += 0.057 * cut * sin(glyph_uv.y * EH_PI);
		}
		vec2 q = glyph_uv - 0.5;
		float lead = -dot(q, ray);
		float peel = smoothstep(-0.012, 0.25, age + 0.14 * lead);
		float split = smoothstep(0.37 - 0.07 * lead, 0.665 - 0.07 * lead, age);
		float sense = ray.x > 0.0 ? -1.0 : 1.0;
		float pull = smoothstep(0.24, 0.68, age);
		float advance = mix(lead, sense * q.x, split) * 0.068 * pull + (key.x - 0.50) * 0.097 * split;
		if (spark > 0.5) {
			advance = spark > 1.5 ? 0.14 * (key.x - 0.35) + 0.034 * q.x : (key.x - 0.41) * 0.07 + (glyph_uv.x - 0.95) * min(0.213, age);
		}
		float t = clamp(age + advance, 0.0, 1.0);
		float drop = t * t * (0.66 + 0.34 * t);
		float throat = min(0.63 * u_shadow_r * u_res.y, 0.38 * distance_px);
		float radius = mix(distance_px, throat, drop);
		float omega = 0.34 + 0.24 * clock.z;
		// A short baseline above the shadow needs more angular room
		// to keep neighbouring strokes separate.
		omega += 0.77 * (1.0 - smoothstep(0.0, 0.26 * short_side, distance_px));
		// The upper and lower streams wrap opposite limbs. For text
		// near a corner delay the turn until it has room to sweep.
		float spin = (rest.x - hole.x) * (rest.y - hole.y) < 0.0 ? -1.0 : 1.0;
		float room = 1.0 - 0.38 * smoothstep(0.55, 1.19, distance_px / short_side);
		float angle = spin * room * drop * (omega + 1.49 * drop);
		float spread = sin(t * EH_PI);
		float noise = (variant - 0.5) * 0.075 + (key.y - 0.5) * split * 0.14;
		angle += noise * spread * peel;
		vec2 spine = turn_ink(ray, angle);
		vec2 tangent = vec2(-spine.y, spine.x);
		vec2 center = hole + radius * spine;
		// Use the derivative of the curve for a finite cross section
		// even where rotation overtakes the radial plunge.
		vec2 velocity = (throat - distance_px) * spine + spin * room * (omega + 2.98 * drop) * radius * tangent;
		vec2 along = velocity / max(length(velocity), 0.001);
		vec2 across = vec2(-along.y, along.x);
		float em = cell.w;
		float height = min(1.0, short_side / max(14.0 * em, 1.0));
		float life = 1.0 - smoothstep(0.86, 1.0, t);
		if (spark > 0.5) {
			float width = (spark > 1.5 ? 4.1 + key.z * 2.2 : 16.0 + key.z * 6.0) * clamp(em / 32.0, 0.73, 1.5);
			float drift = (key.z - 0.5) * em * (spark > 1.5 ? 1.45 : 0.56);
			pos = center + across * (drift * spread + q.y * width);
			float first = spark > 1.5 ? 0.35 + 0.15 * key.z : 0.11;
			life *= smoothstep(first, first + 0.24, age) * (1.0 - smoothstep(0.93, 1.07, age));
		} else {
			// Perspective rises at the leading edge, then the tangential
			// dimension collapses while each band lengthens along the arc.
			float closeup = 0.144 * smoothstep(0.58, 0.95, variant);
			float z = (0.31 + 0.132 * variant + closeup + lead * 0.12) * peel * height;
			float zoom = 1.0 / (1.0 - z * (1.0 - smoothstep(0.38, 0.82, t)));
			vec2 letter = q * cell.zw * zoom;
			float roll = (variant - 0.5) * 0.48 * peel + angle;
			letter = turn_ink(letter, roll);
			letter += spine * dot(spine, letter) * pull * 0.49;
			vec2 strip = along * q.x * cell.z + across * q.y * cell.w;
			strip *= sense * (1.0 - 0.74 * smoothstep(0.62, 0.99, t));
			pos = center + mix(letter, strip, split);
			if (age < 0.23) {
				vec2 attached = unbow(cell.xy + glyph_uv * cell.zw, extent);
				pos = mix(attached, pos, smoothstep(0.0, 0.21, age + lead * 0.07));
			}
		}
		flight = vec4(t, life, spark, key.y);
	}
	here = pos / u_res;
	VERTEX = pos;
}

float nearby_ink(vec2 at, vec2 lo, vec2 hi, vec3 paper) {
	return ink_contrast(textureLod(page_tex, clamp(at, lo, hi), 0.0).rgb, paper);
}

void fragment() {
	vec2 px = max(fwidth(here), vec2(0.000001));
	vec2 span = SCREEN_PIXEL_SIZE / px;
	vec2 origin = SCREEN_UV - here * span;
	vec2 scale = span / u_res;
	float age = ink_age(clock);
	float heat = smoothstep(0.32, 0.69, flight.x);
	vec3 fire = ink_fire(clock.z);
	float dive = smoothstep(0.76, 0.985, flight.x);
	fire = mix(fire, vec3(1.0, 0.25, 0.041), dive * 0.83);
	vec3 col;
	float alpha = flight.y * u_ink_gain;
	if (flight.z > 0.5) {
		vec2 q = glyph_uv * 2.0 - 1.0;
		float halo = exp(-3.2 * q.y * q.y);
		float pin = exp(-15.0 * abs(q.y));
		float spine = flight.z > 1.5 ? 0.82 * halo + 0.43 * pin : 0.18 * halo + 0.74 * pin;
		float tip = smoothstep(-1.0, 0.64, q.x) * (1.0 - smoothstep(0.58, 1.0, q.x));
		alpha *= spine * tip;
		col = fire + vec3(0.63, 0.72, 0.84) * pin;
	} else {
		vec2 from = origin + (cell.xy + clamp(glyph_uv * cell.zw, vec2(0.5), cell.zw - 0.5)) * scale;
		vec3 page = textureLod(page_tex, from, 0.0).rgb;
		vec3 paper = ink_paper(page_tex, origin, scale, cell);
		float contrast = ink_contrast(page, paper);
		float stroke = smoothstep(0.036, 0.57, contrast);
		vec2 lo = origin + (cell.xy + 0.5) * scale;
		vec2 hi = origin + (cell.xy + cell.zw - 0.5) * scale;
		vec2 d = 0.82 * scale;
		float halo = max(nearby_ink(from + d, lo, hi, paper), nearby_ink(from - d, lo, hi, paper));
		d.y = -d.y;
		halo = max(halo, max(nearby_ink(from + d, lo, hi, paper), nearby_ink(from - d, lo, hi, paper)));
		float lift = ink_release(age, glyph_uv, cell, clock.w);
		vec3 light = fire + vec3(0.78, 0.68, 0.45) * stroke * (0.3 + 0.65 * flight.w);
		float dark = 1.0 - smoothstep(0.39, 0.75, dot(paper, vec3(0.3, 0.6, 0.1)));
		vec3 letter = page + fire * smoothstep(0.04, 0.39, age) * (dark * 0.34 - 0.06);
		// A thin opposing edge keeps the silhouette over the hot disk.
		// It turns to luminous vapour as the stencil breaks apart.
		float edge = 0.67 * smoothstep(0.035, 0.52, halo) * smoothstep(0.0, 0.18, age);
		vec3 fringe = mix(vec3(0.84, 0.9, 0.98), vec3(0.009, 0.02, 0.053), dark);
		fringe = mix(fringe, fire, heat);
		edge *= (1.0 - 0.46 * heat) * (1.0 - stroke);
		col = (mix(letter, light, heat) * stroke + fringe * edge) / max(0.001, stroke + edge);
		alpha *= lift * (stroke + edge);
	}
	COLOR = vec4(col, 1.0) * alpha;
}
