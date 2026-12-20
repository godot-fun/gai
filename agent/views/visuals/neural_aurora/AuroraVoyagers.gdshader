shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraReprise.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraLocomotive.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraAirship.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraGalleon.gdshaderinc"

const int AIRLINER = 7;
const int CLIPPER = 8;
const int PUFF = 1;
const int COACH = 2;
const int ENGINE = 3;
const int HEADLIGHT = 4;
const int EXHAUST = 5;
const int EMBER = 6;

varying flat int kind;
varying flat vec4 state;
varying vec2 loc;

void vertex() {
	int id = INSTANCE_ID;
	float i = float(id);
	float seed = hash21(vec2(i, voyage.z * 12.6));
	kind = 0;
	vec2 p = vec2(0.0);
	float depth = 0.83;
	float height = (0.191 + 0.037 * voyage.z) * mix(0.89, 1.0, smoothstep(1.0, 1.4, extent.x));
	float distance = (extent.x + 1.074) * (voyage.y - 0.431);
	float travel = distance / height;
	float life = 0.0;
	if (subject == TRAIN) {
		float base = -0.979 * rail_height() + 0.006 * height;
		if (id < 22) {
			kind = PUFF;
			life = fract((voyage.x * 5.34 + i) / 22.0);
			loc = (UV - 0.5) * vec2(2.0, -2.0);
			float radius = 0.041 + 0.146 * sqrt(life) + 0.069 * life;
			p = vec2(distance - 0.531 * height, base - 0.984 * height);
			p.x -= 1.57 * life + 0.16 * life * seed;
			p.y -= 0.267 * (1.0 - exp(-life * 5.1)) + 0.13 * life * seed;
			p += (UV - 0.5) * vec2(2.6, 2.0) * radius;
		} else if (id < 30) {
			kind = COACH;
			loc = UV * vec2(2.276, -0.897) + vec2(0.0, 0.897);
			p = vec2(distance, base);
			p.x -= height * (2.363 + (i - 21.0) * 2.276);
			p += loc * vec2(height, -height);
		} else if (id == 30) {
			kind = ENGINE;
			loc = vec2(UV.x, 1.0 - UV.y) * vec2(2.41, 1.0);
			p = vec2(distance + (loc.x - 2.38) * height, base - loc.y * height);
		} else if (id == 31) {
			kind = HEADLIGHT;
			loc = vec2(UV.x, UV.y - 0.5);
			p = vec2(distance - 0.249 * height, base - 0.563 * height) + loc * vec2(0.713, 0.391);
		} else if (id < 48) {
			kind = EXHAUST;
			life = fract(i / 16.0 + 0.891 * travel);
			loc = (UV - 0.5) * vec2(2.0, -2.0);
			p = vec2(distance - 0.48 * height - 0.34 * life, base - 0.14 * height - 0.062 * seed * life);
			p += (UV - vec2(0.5)) * vec2(0.14, 0.066) * (0.46 + life);
		} else {
			kind = EMBER;
			life = fract(voyage.x * (0.81 + seed) + i * 0.618);
			loc = (UV - 0.5) * 2.0;
			p = vec2(distance - (0.74 + 1.14 * seed) * height, base);
			p.x -= life * (0.23 + 0.17 * seed);
			p.y -= life * (1.0 - life) * (0.096 + 0.23 * seed);
			p += loc * vec2(0.0094, 0.0037);
		}
	} else {
		bool afloat = subject == GALLEON || subject == BEACON || subject == PAGODA;
		kind = afloat ? CLIPPER : AIRLINER;
		loc = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * (afloat ? 1.583 : 1.317));
		float time = voyage.x;
		float z = 0.17 + 0.11 * i;
		bool hero = id == 5;
		depth = hero ? 0.89 : z;
		float scale = hero ? (afloat ? 0.365 : 0.442) : 0.079 + 0.136 * seed * depth;
		if (subject == BEACON || subject == PAGODA || subject == ISLES) {
			scale *= subject == ISLES ? 0.476 : 0.33;
		}
		float drift = (voyage.y - 0.5) * (0.84 + 0.147 * seed);
		float x = hero ? drift : (i - 2.0) * 0.472 + drift * z + 0.111 * seed;
		float y = hero ? -0.043 : -0.167 - 0.244 * seed;
		float angle = 0.026 * sin(2.18 * time + seed * 14.0);
		if (afloat) {
			y = -0.003 + 0.008 * cos(2.7 * time + seed * 32.1);
			if (subject == BEACON || subject == PAGODA) {
				x = drift + 0.29;
			}
		} else {
			y += 0.045 * sin(0.96 * time + seed * 16.0);
			angle += 0.13 * cos(0.63 * time + seed * 7.4);
			if (subject == ISLES) {
				y -= 0.199;
				x = drift * 1.61;
			}
		}
		if (subject == GALLEON || subject == AIRSHIP) {
			float focus = smoothstep(-0.051, 1.03, voyage.y);
			float breeze = sin(time * 0.81 + seed * 4.3);
			if (staging == 1 || staging == 4) {
				// A small flotilla passing a larger ship at a different speed.
				if (hero) {
					scale *= 0.79 + 0.164 * focus;
					x -= 0.317;
				} else if (id == 4) {
					depth = 0.614;
					x = 0.536 + 0.26 * drift;
					scale = 0.219 + 0.041 * seed;
					if (!afloat) { y += 0.103; }
				}
			} else if (staging == 2 || staging == 6) {
				if (hero) {
					x += 0.349 - 0.11 * focus;
					scale *= 0.511 + 0.368 * focus;
				} else if (id == 4 || id == 3) {
					depth = 0.814;
					x = (i == 4.0 ? -0.294 : -0.697) + drift * 1.14;
					scale = 0.191 + 0.079 * seed;
					if (!afloat) { y += 0.139; }
				}
			} else if (hero && staging != 0) {
				float pace = staging == 3 ? focus : (1.0 - focus);
				scale *= 0.561 + 0.509 * pace;
				x += 0.137 * (pace - 0.5);
				if (!afloat) { y -= 0.136 * (1.0 - pace) + 0.071 * breeze; }
			}
		}
		if (hero && !afloat) {
			float rise = mix(1.0, approach(), depth);
			float top = (shoreline() + 0.455 * extent.y) / max(0.58, rise);
			y = max(y, scale * 1.31 - top);
		}
		if (!hero && afloat && (subject != GALLEON || id < 3 || staging == 0 || staging == 3 || staging == 5 || staging == 7)) {
			float side = i < 2.5 ? -1.0 : 1.0;
			x = side * (0.61 + 0.342 * abs(i - 1.0 - (side > 0.0 ? 2.1 : 0.0))) + drift * 0.58;
		}
		if (hero) { x *= mix(0.51, 1.0, smoothstep(1.0, 1.64, extent.x)); }
		if ((!hero && subject != AIRSHIP && subject != GALLEON) || id > 5) { scale = 0.0; }
		height = max(0.021, scale);
		p = vec2(x, y) + turn(angle) * vec2(loc.x, -loc.y) * scale;
	}
	float aa = 1.0 / (span * height * mix(1.0, approach(), depth));
	state = vec4(seed, travel, life, aa);
	VERTEX = project_point(p, depth) * span;
}

void fragment() {
	vec4 panel = vec4(0.0);
	if (kind == AIRLINER) {
		panel = dirigible(loc, state.x, state.w);
	} else if (kind == CLIPPER) {
		panel = square_rigger(loc, state.x, state.w);
	} else if (kind == ENGINE) {
		panel = locomotive(loc, state.y, state.w);
	} else if (kind == COACH) {
		panel = carriage(loc, state.x, state.y, state.w);
	} else if (kind == PUFF) {
		panel = steam_cloud(loc, state.z, state.x);
	} else if (kind == EXHAUST) {
		panel = steam_cloud(loc, state.z, state.x) * 0.67;
	} else if (kind == EMBER) {
		float glow = exp(-length(loc) * 4.2) * sin(PI * state.z);
		panel.rgb = flame_color(state.x) * glow * 0.92;
	} else if (kind == HEADLIGHT) {
		float beam = glow_line(loc.y, 0.019 + 0.142 * loc.x) * exp(-4.61 * loc.x);
		float gas = turbulence(loc * vec2(14.0, 8.0) + voyage.x);
		panel.rgb = brass() * beam * (0.39 + 0.71 * gas);
	}
	COLOR = vec4(radiance(panel.rgb, FRAGCOORD.xy), panel.a);
}
