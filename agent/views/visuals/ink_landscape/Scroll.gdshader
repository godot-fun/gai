shader_type canvas_item;
render_mode unshaded;

#include "Paper.gdshaderinc"

// These are ink-coverage plates. White is the unpainted canvas, including
// the snow and mist. Plate order and normalized anchors live in InkPage.
uniform sampler2D ranges : filter_linear_mipmap, repeat_disable;
uniform sampler2D shore : filter_linear_mipmap, repeat_disable;
uniform sampler2D bough : filter_linear_mipmap, repeat_disable;
uniform sampler2D titles : filter_linear_mipmap, repeat_disable;
uniform int season = 1;
uniform vec2 extent = vec2(1440.0, 810.0);
uniform vec4 shore_rect;
uniform vec4 bough_rect;
uniform float far_height;
uniform float shore_line;
uniform float shore_foot;
uniform float bough_foot;
uniform vec2 sun;
uniform float sun_radius = 0.047;
uniform vec2 title_at;
uniform float spread = 0.0;
uniform float wind = 0.0;
uniform float current = 0.0;
uniform vec3 wet = vec3(0.0);
uniform vec3 front = vec3(1.0);
uniform float drying = 0.0;
uniform float passage = 1.0;
uniform bool outgoing = false;

const int SPRING = 0;
const int SUMMER = 1;
const int AUTUMN = 2;
const int WINTER = 3;
const float FAR_BANK = 0.685;
const float NEAR_LINE = 0.897;
const vec3 CINNABAR = vec3(0.789, 0.211, 0.138);
const vec3 MOON = vec3(1.0, 0.904, 0.727);

#include "Pigment.gdshaderinc"
#include "Sky.gdshaderinc"
#include "Shore.gdshaderinc"
#include "Lake.gdshaderinc"
#include "Seal.gdshaderinc"

// Two leaves meet in a wet, ragged seam only during a change of season.
// The seam is in page coordinates, independent of the motifs to either side.
float passing_mist(vec2 uv, float aspect, float fibre) {
	if (passage >= 1.0) {
		return outgoing ? 0.0 : 1.0;
	}
	float billow = wash_noise(uv * vec2(aspect * 3.9, 5.5));
	float distance = uv.x - 1.0 + mix(-0.37, 1.37, passage);
	distance += 0.14 * (uv.y - 0.5) + 0.34 * (billow - 0.5) + 0.012 * (fibre - 0.5);
	return smoothstep(-0.126, 0.105, outgoing ? -distance : distance);
}

void fragment() {
	float aspect = extent.x / extent.y;
	float fibre = grain(floor(UV * extent));
	float weight = passing_mist(UV, aspect, fibre);
	if (weight < 0.001) {
		discard;
	}
	// In autumn, bring the pagoda to the left and let the maple frame the
	// upper right. The inscription and the disturbances in the water stay put.
	vec2 p = season == AUTUMN ? vec2(1.0 - UV.x, UV.y) : UV;
	vec2 metres = p * vec2(aspect, 1.0);
	vec2 far_size = vec2(1.0, far_height);
	vec2 distant = (p - vec2(0.0, FAR_BANK)) / far_size + vec2(0.0, 0.939);
	vec2 bank_uv = (p - shore_rect.xy) / shore_rect.zw;
	vec2 tree = (p - bough_rect.xy) / bough_rect.zw;
	bool overhang = season == AUTUMN && p.y < 0.586;
	if (season == AUTUMN && !overhang) {
		tree.y = (p.y - NEAR_LINE) / bough_rect.w + bough_foot;
	}

	vec2 flow = vec2(metres.x * 2.82 - wind * 0.081, p.y * 16.0);
	flow.y += noise(flow * vec2(0.63, 0.29) + wind * 0.034) * 1.77;
	float cloud = wash_noise(flow);
	float fog = smoothstep(0.39, 0.77, cloud) * smoothstep(0.19, 0.53, p.y);
	float capillary = 0.0;
	if (spread < 3.8 || drying > 0.0) {
		capillary = (wash_noise(metres * 11.0) - 0.5) * 0.78 + (fibre - 0.5) * 0.085;
	}
	float t = spread + capillary;
	float far_age = t - 0.34 - abs(p.x - 0.15) * 1.82 - max(0.0, distant.y - 0.22) * 0.65;
	float bank_age = t - 0.83 - length((bank_uv - vec2(0.72, 0.155)) * vec2(1.42, 1.07));
	vec2 root = vec2(0.075, overhang ? 0.08 : 0.85);
	float tree_age = t - 1.49 - length((tree - root) * vec2(1.39, 0.94));
	float retreat = 3.3 * drying - 0.64 * p.y - capillary * smoothstep(0.0, 0.13, drying);
	far_age = min(far_age, 0.69 - retreat);
	bank_age = min(bank_age, 1.07 - retreat);
	tree_age = min(tree_age, 1.42 - retreat);

	vec4 paint = sky(p, aspect, fibre, cloud, min(t - 0.67, 1.4 - retreat));
	float haze = valley_light(p, cloud) * smoothstep(0.15, 1.6, t);
	if (night) {
		float glow = 1.0 - smoothstep(0.0, 0.41, length((p - sun) * vec2(aspect, 1.04)));
		float ridge = smoothstep(0.59, 1.05, p.x) * (1.0 - smoothstep(0.13, 0.46, abs(p.y - 0.38)));
		float backlight = (0.33 * ridge + 0.17 * glow) * smoothstep(0.23, 1.0, t);
		haze += backlight * (0.61 + 0.58 * cloud) * (1.0 - paint.a);
		vec3 silver = season == AUTUMN ? vec3(0.819, 0.671, 0.56) : vec3(0.628, 0.745, 0.803);
		paint = glaze(paint, silver, min(0.75, haze));
	} else {
		paint = glaze(paint, vec3(0.46, 0.53, 0.54), haze * 0.076);
	}
	float far_weight = (0.50 - 0.19 * smoothstep(0.24, 0.49, p.x)) * (1.0 - 0.43 * fog);
	far_weight *= 1.0 - smoothstep(0.31, 0.55, bank_uv.x + bank_uv.y * 0.19);
	vec3 paths = vec3(p.x * 1.27, bank_uv.y, length(tree - root));
	vec3 travel = paths + 0.16 * (cloud - 0.5) - front * 1.41 + 0.21;
	vec3 pigment = wet * (0.33 + 2.32 * (1.0 - smoothstep(vec3(0.0), vec3(0.4), abs(travel))));
	if (night && season == WINTER) {
		paint = snowcap(paint, distant, far_age);
	}
	paint = paint_plate(paint, ranges, distant, far_size, far_weight, far_age, pigment.x);
	if (season == WINTER) {
		paint = hearth_smoke(paint, bank_uv, bank_age);
	}
	if (night && (season == SPRING || season == WINTER)) {
		paint = moonlit_paper(paint, bank_uv, bank_age);
	}
	paint = paint_plate(paint, shore, bank_uv, shore_rect.zw, 1.00 - 0.37 * fog, bank_age, pigment.y);
	if (season == SUMMER) {
		paint = cascade(paint, bank_uv, bank_age);
	}
	if (night) {
		paint = lamplight(paint, bank_uv, bank_age);
	}
	if (p.y > FAR_BANK) {
		paint = lake(paint, p, aspect, bank_uv, tree, t, fibre);
	}
	// The hanging maple and the low reeds share an atlas, even when the
	// narrow layout moves the reeds far away from their original position.
	if (season < AUTUMN || (overhang ? tree.y < 0.56 : tree.y > 0.65)) {
		paint = paint_plate(paint, bough, tree, bough_rect.zw, 1.01, tree_age, pigment.z);
	}
	paint += xuan_paper(UV * extent, fibre) * (1.0 - paint.a);
	paint *= 1.0 - smoothstep(1.14, 2.85, retreat);
	float script_age = max(spread - 2.06, 1.4 * impression);
	if (outgoing) {
		float lift = 1.0 - smoothstep(0.075, 0.235, passage);
		paint = mix(paint, inscription(paint, UV, fibre, script_age), lift);
	} else {
		paint = inscription(paint, UV, fibre, min(script_age, (passage - 0.57) * 3.52));
	}
	float alpha = paint.a * COLOR.a * weight * (0.98 + 0.04 * fibre);
	if (alpha > 0.001) {
		alpha *= clear_paper(SCREEN_UV);
	}
	COLOR = vec4(paint.rgb / max(0.0001, paint.a), alpha);
}
