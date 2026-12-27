shader_type canvas_item;
render_mode unshaded;

uniform vec2 viewport_size = vec2(1920.0, 1080.0);
uniform float elapsed = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 accent_color : source_color = vec4(0.3, 0.4, 0.7, 1.0);
uniform float dark_theme : hint_range(0.0, 1.0) = 0.0;
uniform int effect_mode = 0;
uniform float seed = 1.0;
uniform float crossing;
uniform int incoming_mode;
uniform vec4 incoming_color : source_color;
uniform float incoming_seed;
uniform sampler2D incoming : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D ranges : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D temple : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec4 theme_tint : source_color;
uniform vec4 paper : source_color = vec4(0.0);
uniform float reading = 0.0;
uniform float scroll_time;
uniform float horizon;
uniform float spread;
uniform float closing;
uniform float dial_reveal;
uniform float dome;
uniform float lens = 1.0;
uniform float currents;
uniform vec2 active_axis;
uniform vec2 wheel_radii;
uniform vec2 bearing;
uniform float sweep;
uniform float item_phase;
uniform float quote_y;
uniform float quote_alpha;
uniform sampler2D peach : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D reeds : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D painting : hint_default_white, filter_linear_mipmap, repeat_disable;


uniform sampler2D noise_tile : filter_linear, repeat_enable;

vec3 star_cell(vec2 cell) {
	return textureLod(noise_tile, (cell + 0.5) / vec2(textureSize(noise_tile, 0)), 0.0).gba;
}


float cloud_noise(vec2 p) {
	vec2 local = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return textureLod(noise_tile, (floor(p) + local + 0.5) / vec2(textureSize(noise_tile, 0)), 0.0).r;
}


float fbm(vec2 point, float grain) {
	float result = 0.0;
	float weight = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		result += cloud_noise(point + vec2(1.89, 0.513) * grain) * weight;
		point = point * 2.03 + vec2(7.1, 3.7);
		weight *= 0.5;
	}
	return result;
}


// Stable across changes of trigram, unlike the seeded weather noise.
float paper_hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}


// Premultiplied over, converted back to straight alpha only at the canvas boundary.
vec4 wash(vec4 under, vec3 tint, float amount) {
	return mix(under, vec4(tint, 1.0), clamp(amount, 0.0, 1.0));
}

#include "TaiChiSky.gdshaderinc"
#include "TaiChiWeather.gdshaderinc"
#include "TaiChiCrossing.gdshaderinc"
#include "TaiChiGalaxy.gdshaderinc"

// The close branch and near bank frame the scroll at different depths.
// Their original rice-paper ground is removed by measuring ink coverage.
vec4 garden(vec4 base, vec2 uv, float aspect, float t, float wide, float hierarchy, vec3 gilt) {
	float retreat = spread + 0.22 * sin(t * 0.18);
	float margin = mix(0.236, 0.31, wide) - retreat * 0.042;
	float alpha = (1.0 - 0.93 * opacity) * (1.0 - 0.75 * dome * (1.0 - closing));
	if (uv.x > 1.0 - margin && uv.y < 0.45) {
		float scale = min(margin * aspect, 0.49);
		vec2 st = vec2((1.0 - uv.x) * aspect / scale, uv.y * 1.5 / scale + 0.04);
		vec3 bloom = textureLod(peach, st, 0.78).rgb;
		float edge = (1.0 - smoothstep(0.84, 1.0, st.x)) * (1.0 - smoothstep(0.87, 0.99, st.y));
		float branch = 1.0 - bloom.r;
		float color = max(0.0, bloom.r - bloom.g);
		vec3 wood = mix(vec3(0.13, 0.11, 0.12), vec3(0.38, 0.55, 0.61), dark_theme);
		vec3 petal = mix(vec3(0.87, 0.11, 0.24), vec3(1.0, 0.57, 0.47), dark_theme);
		float strength = alpha * edge * (1.0 - 0.74 * hierarchy) * (1.0 - 0.42 * spread);
		base = wash(base, wood, strength * branch * 0.86);
		base = wash(base, mix(petal, gilt, 0.21), strength * smoothstep(0.014, 0.57, color));
	}
	if (uv.x < margin && uv.y > 0.65) {
		float scale = min(margin * 1.09 * aspect, 0.54);
		vec2 st = vec2(uv.x * aspect, (uv.y - 1.0) * 2.0) / scale + vec2(0.013, 0.78);
		vec3 stem = textureLod(reeds, st, 0.56).rgb;
		float edge = (1.0 - smoothstep(0.75, 1.0, st.x)) * smoothstep(0.02, 0.22, st.y);
		float reed = (1.0 - stem.b) * edge * alpha;
		vec3 ochre = mix(vec3(0.10, 0.19, 0.22), vec3(0.49, 0.61, 0.57), dark_theme);
		base = wash(base, mix(ochre, gilt, clamp((stem.r - stem.b) * 5.0, 0.0, 1.0)), reed * 0.91);
	}
	return base;
}


vec4 valley(vec2 uv) {
	float aspect = viewport_size.x / max(1.0, viewport_size.y);
	float t = scroll_time;
	float wide = smoothstep(0.75, 1.45, aspect);
	float open = smoothstep(0.0, 2.15, t);
	float compass = spread * (1.0 - closing * 0.2);
	float hierarchy = smoothstep(7.2, 11.0, t) * (1.0 - spread);
	float duality = smoothstep(2.2, 3.45, t) * (1.0 - smoothstep(4.45, 5.8, t));
	float depth = max(0.0, uv.y - horizon);
	float water = smoothstep(0.0, 0.003, depth);
	float noise = paper_hash(floor(uv * viewport_size));
	float wave = 0.0;
	vec2 q = uv;
	if (depth > 0.0) {
		vec2 pool = vec2(uv.x * 17.0 * aspect, sqrt(depth) * 220.0 - t * 1.7);
		wave = cloud_noise(pool) * 0.68 + cloud_noise(pool * vec2(3.8, 2.1) + vec2(t, t * 0.45)) * 0.32;
		q.y = horizon - depth * 1.42 + (wave - 0.5) * 0.17 * smoothstep(0.0, 0.05, depth);
		q.x += (wave - 0.5) * 0.048;
	}
	float drift = 0.018 * sin(t * 0.095);
	float fog = cloud_noise(vec2(q.x * 4.0 + t * 0.053, q.y * 24.0)) - 0.5;
	// Keep the pass in proportion when a tall, narrow window crops the scroll.
	float distance_y = (horizon - q.y) * mix(1.54, 1.0, smoothstep(0.42, 1.24, aspect));
	float x = (q.x - 0.5) * mix(0.9, 0.81, compass) + 0.5;
	// A distant pass, a nearer monastery, then their broken reflections.
	vec2 far_uv = vec2(x + drift, 0.79 - distance_y * 1.57);
	vec2 near_uv = vec2(1.0 - (1.0 - q.x) * (1.98 + compass * 0.44) - 0.029 + drift * 1.4, 0.95 - distance_y * 1.85);
	float ridge = 1.0 - textureLod(ranges, far_uv, 0.5 + water * 1.7).r;
	vec3 monastery = textureLod(temple, near_uv, 0.1 + water * 1.5).rgb;
	float stone = (1.0 - min(monastery.g, monastery.b)) * smoothstep(0.0, 0.23, near_uv.x);
	float map = smoothstep(0.0, 0.12, distance_y + fog * 0.027);
	float veil = smoothstep(0.05, 0.45, abs(uv.x - 0.5)) * 0.86 + 0.14;
	veil *= mix(0.5, 1.0, wide) * (1.0 - smoothstep(0.12, 0.34, depth));
	veil *= mix(1.0, 0.23 + wave * 0.34, water);
	// Reserve an empty aperture for the compass and a quiet band behind the labels.
	float radial = length((uv - vec2(0.5)) * vec2(aspect, 1.0)) / min(1.0, aspect);
	veil *= 1.0 - 0.91 * spread * (1.0 - smoothstep(0.45, 0.59, radial));
	veil *= 1.0 - 0.75 * duality * (1.0 - smoothstep(0.04, 0.17, abs(uv.y - 0.5)));
	veil *= mix(0.9, 1.0, wide) * (1.0 - hierarchy * (1.0 - smoothstep(0.24, 0.39, abs(uv.x - 0.5))) * 0.78);
	float ink = (ridge * (0.83 + fog * 0.33) + stone * 0.92) * map * veil;
	vec3 jade = mix(vec3(0.04, 0.15, 0.18), vec3(0.42, 0.74, 0.76), dark_theme);
	jade = mix(jade, theme_tint.rgb, 0.19);
	vec3 gilt = mix(vec3(0.68, 0.23, 0.10), vec3(1.0, 0.77, 0.43), dark_theme);
	// Thin banks of drifting mist separate the dark shore from the lit crests.
	float mist = cloud_noise(vec2(q.x * 5.0 - t * 0.04, distance_y * 23.0 + fog));
	float vapor = smoothstep(0.32, 0.84, mist) * exp(-abs(distance_y - 0.09) * 8.4);
	vec3 shade = mix(jade, vec3(0.07, 0.18, 0.34), dark_theme * 0.79);
	float high = smoothstep(0.035, 0.42, distance_y + 0.09 * fog);
	vec3 cliff = mix(shade, jade, 0.27 + 0.73 * high);
	vec4 paint = wash(vec4(0.0), cliff, ink * (0.75 + noise * 0.07));
	paint = wash(paint, jade, vapor * veil * (0.17 + 0.14 * high));
	float waterlight = water * (0.16 + 0.42 * wave) * (1.0 - smoothstep(0.02, 0.31, depth));
	paint = wash(paint, jade, waterlight * 0.25 * (1.0 - 0.92 * spread * (1.0 - smoothstep(0.42, 0.57, radial))));
	float window = max(monastery.r - monastery.b, 0.0) * 3.2 * map * veil;
	paint = wash(paint, gilt, window);
	// Lunar disc rises out of the wash, then moves into the outer margin.
	float left_margin = smoothstep(0.63, 0.94, aspect);
	float moon_x = mix(0.5, mix(mix(0.153, 0.224, wide), 0.119, max(spread, hierarchy)) + drift * 0.62, left_margin);
	float moon_y = 0.198 + (1.0 - open) * 0.145 - 0.076 * max(spread, hierarchy) + 0.02 * cos(t * 0.09);
	moon_y = mix(0.103, moon_y, wide);
	vec2 m = (uv - vec2(moon_x, moon_y)) * vec2(aspect, 1.0);
	float r = length(m);
	float radius = mix(0.053, 0.036, max(spread, hierarchy)) * min(1.0, aspect);
	float pixel = 1.0 / viewport_size.y;
	float halo = exp(-r * 14.0) * 0.38;
	float disc = 1.0 - smoothstep(radius - pixel, radius + pixel, r);
	float cloud = cloud_noise(vec2(uv.x * 12.0 - t * 0.04, uv.y * 83.0)) * 0.12 + fog * 0.25;
	float lunar_ink = 0.0;
	if (r < radius * 1.15) {
		vec2 crust = m / radius;
		float marble = cloud_noise(crust * 2.4 + 3.0) + 0.48 * cloud_noise(crust * 8.1);
		lunar_ink = smoothstep(0.54, 1.26, marble) * 0.17 + smoothstep(0.33, 1.0, r / radius) * 0.09;
	}
	float moon = disc * (0.97 - cloud - noise * 0.06 - lunar_ink) + halo * (1.0 - disc * 0.78);
	moon += (1.0 - smoothstep(0.0, pixel * 1.3, abs(r - radius * 1.19))) * 0.43;
	float blaze = smoothstep(0.54, 0.85, wave) * exp(-abs(m.x) / (0.022 + depth * 0.23));
	moon += water * blaze * (1.0 - smoothstep(0.08, 0.31, depth)) * 0.82;
	float sky_room = 1.0 - hierarchy * (1.0 - smoothstep(0.848, 0.926, aspect));
	sky_room *= mix(1.0, smoothstep(0.455, 0.53, radial), spread);
	vec3 lunar_tint = mix(gilt, vec3(1.0, 0.96, 0.79), disc * dark_theme * 0.64);
	float front = 1.0 - clamp(map * ridge, 0.0, 1.0);
	float ray = exp(-abs(m.x + m.y * 0.17) * 8.0) * smoothstep(0.0, 0.12, m.y);
	ray *= 1.0 - smoothstep(0.19, 0.42, m.y);
	paint = wash(paint, gilt, ray * front * sky_room * (0.096 + fog * 0.09));
	paint = wash(paint, lunar_tint, moon * front * sky_room);
	float shore = exp(-abs(uv.y - horizon) * 154.0) * (0.62 + fog);
	paint = wash(paint, jade, shore * veil * 0.36);
	// On a tall canvas the moon is centered above the subtitles and source
	// passages. Soften its reflected highlights only while that type is visible.
	if (aspect < 1.45 && uv.y > 0.54) {
		float captions = smoothstep(2.6, 3.5, t) * (1.0 - smoothstep(8.1, 9.8, t));
		float below_wheel = (uv.y - 0.5) * viewport_size.y - 0.5 * viewport_size.x;
		float notes = closing * (1.0 - smoothstep(55.0, 95.0, abs(below_wheel - 47.0)));
		float reserved = max(captions * (1.0 - smoothstep(0.76, 0.94, uv.y)), notes);
		paint *= 1.0 - 0.95 * reserved * (1.0 - wide) * smoothstep(0.54, 0.66, uv.y);
	}
	float reveal = 1.0 - smoothstep(open * 0.84 - 0.14, open * 0.84 + 0.1, abs(uv.x - 0.5) + fog * 0.1);
	float gap = (1.0 - disc) * (1.0 - smoothstep(0.04, 0.39, ink));
	gap *= 1.0 - hierarchy * 0.88 * (1.0 - smoothstep(0.3, 0.4, abs(uv.x - 0.5)));
	paint = heavens(paint, uv, gap, gilt);
	paint *= 1.0 - opacity * 0.56;
	paint = garden(paint, uv, aspect, t, wide, hierarchy, gilt);
	return paint * reveal * smoothstep(0.0, 0.36, t);
}

// Only the live chat supplies paper. Keep a feathered patch beneath the
// inscription, then draw it inwards to follow the compass. Leave the rest
// of the interface and the corners of the lake transparent.
float ink_backing(vec2 uv) {
	float side = min(viewport_size.x, viewport_size.y);
	vec2 p = (uv - 0.5) * viewport_size / side;
	float radius = length(p);
	float disk = 1.0 - smoothstep(0.465, 0.575, radius);
	if (spread >= 1.0) {
		// Narrow windows place the quotation and source passages below the rim.
		float note = max(quote_y / side, closing * (0.5 * viewport_size.y / side + 0.68));
		float below = 1.0 - smoothstep(note + 0.045, note + 0.135, uv.y * viewport_size.y / side);
		return max(disk, below * smoothstep(0.38, 0.47, p.y) * (1.0 - smoothstep(0.43, 0.53, abs(p.x))));
	}
	float t = scroll_time;
	vec2 margins = vec2(min(0.4 * viewport_size.x, 680.0), 0.187 * side) / side;
	float title = 1.0 - smoothstep(0.0, 0.14, length(max(abs(p) - margins, vec2(0.0))));
	float jade = 1.0 - smoothstep(0.38, 0.535, length(p - vec2(0.0, 0.033)));
	float marks = mix(title, jade, smoothstep(4.5, 5.64, t));
	vec2 region = abs(uv - vec2(0.48, 0.365)) - vec2(0.323, 0.246);
	float tree = 1.0 - smoothstep(0.0, 0.112, length(max(region, vec2(0.0))));
	marks = mix(marks, tree, smoothstep(8.1, 10.94, t));
	return mix(marks, disk, spread) * smoothstep(0.0, 0.46, t);
}


void fragment() {
	vec2 dial_uv = (UV - 0.5) / lens + 0.5;
	vec4 paint = vec4(0.0);
	if (dome < 1.0 || impact_time > 0.58) {
		paint = valley(UV);
	}
	if (opacity > 0.0) {
		paint = changing_landscape(paint, UV);
		if (quote_y > 0.0 && quote_alpha > 0.0) {
			float gap = abs(UV.y * viewport_size.y - quote_y);
			float margin = 1.0 - smoothstep(0.29, 0.49, abs(UV.x - 0.5));
			paint *= 1.0 - quote_alpha * margin * 0.95 * (1.0 - smoothstep(7.0, 46.0, gap));
		}
	}
	if (dome > 0.0) {
		paint = firmament(paint, dial_uv);
	}
	if (dial_reveal > 0.0) {
		paint = astrolabe(paint, dial_uv);
	}
	if (paper.a > 0.0) {
		float backing = ink_backing(UV);
		// In the chat, show the sky as transparent stardust around the
		// instrument. Preserve the host window in the quieter lanes.
		vec3 contrast = abs(paint.rgb - paint.a * paper.rgb);
		float lights = smoothstep(0.04, 0.67, max(contrast.r, max(contrast.g, contrast.b)));
		paint *= 1.0 - dome * (1.0 - closing) * (1.0 - backing) * (0.88 - 0.69 * lights);
		paint += vec4(paper.rgb, 1.0) * (paper.a * backing * (1.0 - paint.a));
		float shore = max(smoothstep(0.23, 0.48, abs(UV.x - 0.5)), smoothstep(0.74, 1.0, UV.y));
		// The center recedes first. A little light remains on the mountains.
		paint *= mix(1.0, 0.055 + 0.185 * shore, reading);
		float corners = smoothstep(0.19, 0.38, abs(UV.x - 0.5));
		paint *= 1.0 - corners * (1.0 - smoothstep(0.01, 0.103, UV.y)) * 0.92;
	}
	COLOR *= vec4(paint.rgb / max(paint.a, 0.0001), paint.a);
}
