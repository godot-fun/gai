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
uniform float far_bank;
uniform float near_line;
uniform float page_time;
uniform float seconds;
uniform int term;
uniform float phase = 0.5;
uniform vec3 climate;
uniform vec4 airflow;
uniform int vision = 0;
uniform vec3 weather;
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
uniform vec4 seam = vec4(-1.0, 0.0, 0.0, 0.0);
uniform bool outgoing = false;

const int SPRING = 0;
const int SUMMER = 1;
const int AUTUMN = 2;
const int WINTER = 3;
const int BAMBOO = 4;
const int LOTUS = 5;
const int PLUM = 6;
const int TEMPLE = 7;
const int MOON_RIVER = 8;
const int DESERT = 9;
const int SHU = 10;
const int JADE = 11;
const int STUDY = 12;
const int HOME = 13;
const int REEDS = 14;
const int ORCHID = 15;
const int HARBOR = 16;
const int ISLE = 17;
const int KUN = 1;
const int DEER = 2;
const int STARS = 3;
const int DRAGON = 4;
const vec3 CINNABAR = vec3(0.789, 0.211, 0.138);
const vec3 MOON = vec3(1.0, 0.904, 0.727);

#include "Pigment.gdshaderinc"
#include "Stroke.gdshaderinc"
#include "Passage.gdshaderinc"
#include "Stars.gdshaderinc"
#include "Sky.gdshaderinc"
#include "Seasons.gdshaderinc"
#include "Shore.gdshaderinc"
#include "WaterLight.gdshaderinc"
#include "Lake.gdshaderinc"
#include "Vistas.gdshaderinc"
#include "Courtyard.gdshaderinc"
#include "Dream.gdshaderinc"
#include "Reflection.gdshaderinc"
#include "Voyage.gdshaderinc"
#include "Seal.gdshaderinc"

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
	vec2 distant = (p - vec2(0.0, far_bank)) / far_size + vec2(0.0, 0.939);
	vec2 bank_uv = (vec2(season == PLUM ? 1.0 - p.x : p.x, p.y) - shore_rect.xy) / shore_rect.zw;
	vec2 tree = (p - bough_rect.xy) / bough_rect.zw;
	if (season == JADE) {
		bank_uv.x += (1.0 - 1.0 / shore_rect.z) * smoothstep(0.0, 36.0, page_time);
	}
	bool overhang = season == AUTUMN && p.y < 0.586;
	if (season == AUTUMN && !overhang) {
		tree.y = (p.y - near_line) / bough_rect.w + bough_foot;
	}

	float level = 13.6 + 4.69 * sin(float(season) * 4.23);
	vec2 flow = vec2(metres.x * 2.82 + wind * 0.081 + 0.057 * breeze(UV), p.y * level);
	flow += vec2(float(season) * 8.73 + weather.x * 0.12, float(season) * 1.64);
	flow.y += noise(flow * vec2(0.63, 0.29) + wind * 0.034) * 1.77;
	float cloud = wash_noise(flow);
	float fog = smoothstep(0.39, 0.77, cloud) * smoothstep(0.19, 0.53, p.y);
	float capillary = 0.0;
	if (spread < 3.8 || drying > 0.0) {
		capillary = (wash_noise(metres * 11.0) - 0.5) * 0.78 + (fibre - 0.5) * 0.085;
	}
	float t = spread + capillary;
	vec3 times = arrival(p, distant, bank_uv, tree, overhang, fibre);
	float far_age = times.x;
	float bank_age = times.y;
	float tree_age = times.z;
	vec2 root = vec2(0.075, overhang ? 0.08 : 0.85);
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
	paint = seasonal_air(paint, p, fog, cloud);
	if (voyage) {
		paint = journey(paint, p, aspect, fog, cloud, min(t, 4.35 - retreat * 1.83), fibre);
	} else {
		float far_weight = (0.50 - 0.19 * smoothstep(0.24, 0.49, p.x)) * (1.0 - 0.43 * fog);
		if (season == SUMMER && (term == 7 || term == 8)) {
			far_weight = (0.69 + 0.22 * (1.0 - fog)) * (1.0 - smoothstep(0.16, 0.74, bank_uv.x + 0.043));
		} else if (season == WINTER && !night) {
			far_weight *= 0.44 * (1.0 - smoothstep(0.024, 0.54, p.x));
		} else if (season == LOTUS || season == PLUM) {
			far_weight *= 0.37;
		} else if (season == JADE) {
			far_weight *= 0.25;
		} else {
			far_weight *= 1.0 - smoothstep(0.31, 0.55, bank_uv.x + bank_uv.y * 0.19);
		}
		vec3 paths = vec3(p.x * 1.27, bank_uv.y, length(tree - root));
		vec3 travel = paths + 0.16 * (cloud - 0.5) - front * 1.41 + 0.21;
		vec3 pigment = wet * (0.33 + 2.32 * (1.0 - smoothstep(vec3(0.0), vec3(0.4), abs(travel))));
		bool snow = season == WINTER || season == PLUM;
		bool show_bank = season != STUDY && season != LOTUS && (season != WINTER || night);
		if (season == WINTER && vision != DEER) {
			far_weight *= 1.0 - 0.93 * airflow.y;
		}
		if (night && snow) {
			paint = snowcap(paint, distant, far_age);
		}
		if (season != DESERT && season != BAMBOO) {
			paint = paint_plate(paint, ranges, distant, far_size, far_weight, far_age, pigment.x);
		}
		if (snow && show_bank) {
			paint = hearth_smoke(paint, bank_uv, bank_age);
		}
		if (night && (season == SPRING || snow)) {
			paint = moonlit_paper(paint, bank_uv, bank_age);
		}
		if (show_bank) {
			float fade = shore_rect.y > 0.0 && season != JADE ? smoothstep(0.0, 0.106, bank_uv.y) : 1.0;
			if (season == ORCHID && shore_rect.x > 0.0) {
				float edge = bank_uv.x + 0.052 * (cloud - 0.5) + 0.021 * (fibre - 0.5);
				float section = smoothstep(0.009, 0.162, shore_rect.x);
				fade *= smoothstep(0.0, 0.039, bank_uv.x) * mix(1.0, smoothstep(0.013, 0.176, edge), section);
			}
			float strength = (1.0 - 0.49 * airflow.y) - (season == DESERT ? 0.09 : 0.37) * fog;
			if (season == JADE) {
				float tideline = 0.817 + 0.047 * (cloud - 0.5) + 0.021 * (fibre - 0.5);
				fade *= 1.0 - smoothstep(tideline - 0.048, tideline + 0.033, bank_uv.y);
			}
			paint = paint_plate(paint, shore, bank_uv, shore_rect.zw, fade * strength, bank_age, pigment.y);
		}
		if (season == SUMMER) {
			paint = cascade(paint, bank_uv, bank_age);
		}
		if (night && (season <= WINTER || season == PLUM || season == MOON_RIVER)) {
			paint = lamplight(paint, bank_uv, bank_age);
		}
		paint = vista(paint, bank_uv, bank_age, cloud, fibre);
		if (season == ORCHID) {
			paint = winding_stream(paint, bank_uv, bank_age, fibre);
			if (aspect > 2.2) {
				paint = paint_plate(paint, bough, tree, bough_rect.zw, 0.789 * smoothstep(2.2, 3.15, aspect), tree_age, pigment.z);
			}
		}
		if (season == HOME) {
			paint = returning_light(paint, bank_uv, bank_age);
		}
		paint = sea_of_clouds(paint, p, cloud, fibre);
		if (p.y > far_bank && season != BAMBOO && season != STUDY) {
			paint = lake(paint, p, aspect, bank_uv, tree, t, fibre);
		}
		paint = sunbreak(paint, p, aspect, cloud, fibre);
		if (season == STUDY) {
			paint = moon_window(paint, p, tree, bank_uv, vec3(far_age, bank_age, tree_age), fibre);
		}
		paint = winter_in_water(paint, UV, fibre);
		paint = hull(paint, UV, fibre);
		// The hanging maple and the low reeds share an atlas.
		bool divided = season == AUTUMN || season == WINTER;
		if ((season < DESERT || season == HOME || season == ISLE) && (!divided || (overhang ? tree.y < 0.56 : tree.y > 0.65))) {
			float weight_near = season == WINTER && !night ? 0.73 : 1.01;
			if (season == WINTER && vision != DEER) { weight_near *= 1.0 - airflow.y; }
			paint = paint_plate(paint, bough, tree, bough_rect.zw, weight_near, tree_age, pigment.z);
		}
		paint = frost_edge(paint, p, tree, fibre, tree_age);
		if (vision == DEER) {
			paint = deer_bank(paint, p, tree_age, fibre);
		} else if (vision == DRAGON) {
			paint = breathing_ridge(paint, bank_uv, bank_age, cloud);
		}
	}
	paint += xuan_paper(UV * extent, fibre) * (1.0 - paint.a);
	paint *= 1.0 - smoothstep(1.14, 2.85, retreat);
	if (drying <= 0.51) {
		paint = ink_drop(paint, p, aspect, fibre);
	}
	vec2 span = extent * SCREEN_PIXEL_SIZE;
	vec2 corner = SCREEN_UV - UV * span;
	float script_age = max(spread - 2.06, 1.4 * impression);
	if (outgoing) {
		float lift = 1.0 - smoothstep(0.075, 0.235, passage);
		paint = mix(paint, inscription(paint, UV, fibre, script_age, corner, span), lift);
	} else {
		paint = inscription(paint, UV, fibre, min(script_age, (passage - 0.57) * 3.52), corner, span);
	}
	paint = passage_veil(paint, UV, cloud, fibre);
	paint *= COLOR.a;
	if (drying > 0.51 && drying < 1.0 && spread > 0.18) {
		// The last bead outlives the soaking paper, but leaves with the
		// parent control and still respects the text underneath the scroll.
		float last = clamp(COLOR.a / max(0.058, 1.0 - drying), 0.0, 1.0);
		vec4 bead = ink_drop(vec4(0.0), p, aspect, fibre) * last;
		paint = bead + paint * (1.0 - bead.a);
	}
	float alpha = paint.a * weight * (0.98 + 0.04 * fibre);
	if (alpha > 0.001) {
		alpha *= clear_paper(SCREEN_UV);
	}
	COLOR = vec4(paint.rgb / max(0.0001, paint.a), alpha);
}
