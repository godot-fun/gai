shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraPavilions.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraSkyline.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraIsles.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraArches.gdshaderinc"

const int PAVILION = 1;
const int MOON_BRIDGE = 2;
const int GATE = 3;
const int LAMPS = 4;
const int TOWER = 5;
const int FREEWAY = 6;
const int CRAG = 7;
const int WATERFALL = 8;
const int BEACON_TOWER = 9;
const int BEAM = 10;
const int AQUEDUCT = 11;
const int KEEP = 12;
const int CATHEDRAL = 13;

varying flat int shape;
varying flat vec2 aa;
varying flat vec4 data;
varying vec2 coord;

void vertex() {
	int id = INSTANCE_ID;
	float i = float(id);
	float rng = hash21(vec2(i, voyage.z * 74.0));
	float rnd = hash21(vec2(i + 6.2, 14.3 * voyage.z));
	float depth = 0.56;
	float levels = 1.0;
	vec2 size = vec2(0.0);
	vec2 base = vec2(0.0);
	vec2 uv = vec2(UV.x - 0.5, UV.y - 1.0);
	shape = 0;
	if (subject == PAGODA) {
		float grand_x = -0.31 + 0.112 * cos(voyage.z * 16.2);
		float spread = min(1.0, extent.x * 0.64);
		grand_x *= spread;
		if (id < 61) {
			shape = PAVILION;
			float row = id < 37 ? 0.0 : 1.0;
			depth = 0.52 + 0.17 * row;
			float step_x = 0.063 + 0.042 * row;
			float x = (i - (id < 37 ? 18.0 : 48.5) + 0.41 * (rnd - 0.5)) * step_x;
			float town = smoothstep(0.03, 0.64, abs(x - 0.136)) + 0.21;
			levels = 1.0 + floor(5.47 * rng * rng * town);
			float h = (0.028 + 0.026 * row + 0.036 * levels) * town;
			float w = step_x * (1.17 + 0.54 * rnd);
			base = vec2(x, -0.021 * (1.0 - row));
			size = vec2(w, h);
		} else if (id < 64) {
			shape = PAVILION;
			depth = 0.79;
			levels = 3.0 + floor(3.0 * rng);
			float side = id == 61 ? -1.0 : 1.0;
			base.x = grand_x + side * (id == 63 ? 0.789 : 0.181);
			size = vec2(0.184, 0.187 + 0.118 * rnd);
		} else if (id == 64) {
			shape = PAVILION;
			depth = 0.86;
			levels = 5.0 + float(variant_id % 4);
			size = vec2(0.316 + 0.061 * rnd, 0.373 + 0.023 * levels);
			base.x = grand_x;
		} else if (id == 65) {
			shape = MOON_BRIDGE;
			depth = 0.91;
			base.x = grand_x + 0.383;
			size = vec2(0.824, 0.206);
		}
		if (variant_id == 0 || variant_id == 3) {
			if (id >= 61 && id < 65) {
				base.x = (id % 2 == 0 ? -1.0 : 1.0) * (id >= 63 ? 0.48 : 0.69) * spread;
				size = vec2(0.283, 0.42 + 0.093 * rng);
				levels = 5.0 + floor(2.9 * rng);
			}
			if (id == 65) {
				shape = GATE;
				size = vec2(0.874, 0.565);
				base.x = 0.0;
			}
		} else if (variant_id == 2) {
			if (id == 64) {
				size = vec2(0.76, 0.397);
				levels = 3.0;
				base.x = -0.147;
			} else if (id == 65) {
				base.x = 0.314;
				size = vec2(0.769, 0.188);
			}
		} else if (variant_id == 5 && id >= 63) {
			if (id == 63 || id == 64) {
				size = vec2(0.417, 0.743 + 0.077 * rng);
				base.x = (id == 63 ? -0.63 : 0.64) * spread;
				levels = 8.0 + floor(2.9 * rng);
			} else if (id == 65) {
				size = vec2(1.26, 0.273);
				base.x = 0.0;
			}
		}
		if (id >= 66 && id < 69 && (variant_id == 4 || variant_id == 3 || variant_id == 2)) {
			shape = LAMPS;
			depth = id == 68 ? 1.19 : 0.94;
			base.x = id == 68 ? 0.0 : (id == 67 ? -0.673 : 0.641);
			base.y = id == 68 ? -0.405 : -0.173 - 0.073 * rnd;
			size = id == 68 ? vec2(2.41, 0.383) : vec2(1.21, 0.24);
			if (id == 68 && variant_id == 3) {
				size = vec2(0.0);
			}
		}
	} else if (subject == CITY || (subject == AIRSHIP && variant_id % 2 == 1)) {
		if (id < 75) {
			shape = TOWER;
			float row = id < 36 ? 0.0 : (id < 60 ? 1.0 : 2.0);
			float index = i - (id < 36 ? 17.5 : (id < 60 ? 47.5 : 67.0));
			float spacing = row == 0.0 ? 0.069 : (row == 1.0 ? 0.107 : 0.181);
			float x = (index + 0.24 * (rng - 0.5)) * spacing;
			float towers = smoothstep(0.0, 0.78, abs(x - 0.23));
			if (variant_id == 2 || variant_id == 5) {
				towers = 1.0 - smoothstep(0.07, 0.71, abs(x + 0.14));
			}
			depth = 0.38 + 0.239 * row;
			float area = 0.247 + 0.32 * towers;
			float height = area * (0.251 + 0.71 * square(rng)) * (row == 2.0 ? 0.67 : 1.0);
			size = vec2(spacing * (1.04 + rnd * 0.41), height);
			base = vec2(x, (row - 2.0) * 0.034);
			levels = floor(rnd * 4.13);
		} else if (id == 75 || id == 76) {
			shape = TOWER;
			float side = id == 76 ? -1.0 : 1.0;
			depth = 0.943;
			base.x = side * (id == 76 ? 0.257 : 0.664) * min(1.0, extent.x * 0.64);
			size = vec2(0.223, 0.492 + rnd * 0.142);
			levels = id == 76 ? 4.0 : 2.0;
			if (variant_id >= 3) {
				levels = id == 76 ? 0.0 : 1.0;
				base.x = side * (variant_id == 3 ? 0.46 : 0.29) * min(1.0, extent.x * 0.71);
				size = vec2(0.23 + 0.09 * rng, 0.596 + 0.116 * rnd);
			}
		} else if (variant_id % 3 != 0) {
			shape = FREEWAY;
			size = vec2(1.69 * extent.x, 0.222 + 0.093 * rnd);
			depth = 1.21;
		}
		if (subject == AIRSHIP) {
			size.y *= 0.53;
			base.y *= 0.56;
		}
	} else if (subject == BEACON) {
		bool pair = variant_id == 2 || variant_id == 5;
		float part = floor(i / 3.0);
		float center = -0.296 + 0.089 * sin(13.61 * voyage.z);
		float width = 0.87;
		float height = 0.146;
		float column = 0.433;
		depth = 0.83;
		if (part > 0.0) {
			center = 0.486;
			width = 0.71;
			height = 0.094;
			column = 0.287;
			depth = 0.68;
		} else if (variant_id == 0) {
			center = 0.0;
			width = 1.37;
			column = 0.491;
		}
		center *= min(1.0, extent.x * 0.67);
		if (id < 3 || (id < 6 && pair)) {
			base.x = center;
			if (id % 3 == 0) {
				shape = CRAG;
				size = vec2(width, height);
			} else if (id % 3 == 1) {
				shape = BEACON_TOWER;
				size = vec2(column * 0.39, column);
				base.y -= height * 0.64;
			} else {
				shape = BEAM;
				size = vec2(2.51, 0.537);
				base.y = -height * 0.64 - column * 0.802 + size.y * 0.5;
				rng = hash21(vec2(i - 1.0, voyage.z * 74.0));
			}
		}
	} else if (subject == ISLES || (subject == AIRSHIP && variant_id % 2 == 0)) {
		float index = floor(i * 0.25);
		float k = hash21(vec2(index, 41.8 * voyage.z));
		float drift = hash21(vec2(index, 9.17 + 17.4 * voyage.z));
		bool main_island = index == 8.0;
		depth = 0.267 + 0.071 * index;
		float w = main_island ? 0.68 : (0.129 + 0.39 * k) * depth;
		float h = w * (0.31 + 0.21 * drift);
		float x = (index - 3.63) * 0.239 + 0.29 * (k - 0.49);
		float y = -0.15 + (drift - 0.5) * 0.83;
		if (main_island) {
			x = -0.147;
			y = 0.067;
			if (variant_id == 2) {
				x = 0.0;
				y = -0.091;
			}
		}
		if (subject == AIRSHIP) {
			w *= 0.76;
			h *= 0.76;
			y = 0.081 + 0.269 * (drift - 0.5);
		}
		y += 0.023 * sin(voyage.x * (0.68 + 0.51 * k) + 11.5 * drift);
		x += 0.037 * cos(0.57 * voyage.x + 5.37 * k);
		if (id < 36) {
			if (id % 4 == 0) {
				shape = CRAG;
				base = vec2(x, y);
				size = vec2(w, h);
			} else if (id % 4 == 1) {
				shape = WATERFALL;
				size = vec2(w * 0.211, h * 1.68);
				base = vec2(x + 0.121 * w, y - 0.741 * h + size.y);
			} else {
				shape = variant_id == 3 ? TOWER : ((variant_id == 4 && id % 4 == 2 && rnd > 0.5) ? BEACON_TOWER : PAVILION);
				levels = 2.0 + floor(4.41 * rng);
				size = vec2(w * (shape == BEACON_TOWER ? 0.17 : 0.377), w * 0.426);
				base = vec2(x - 0.079 * w, y - 0.706 * h);
				if (id % 4 == 3) {
					base.x += 0.294 * w;
					base.y += 0.061 * h;
					size *= 0.57;
					levels = 3.0;
				}
			}
		}
	} else if (subject == ARCADES || subject == TRAIN || subject == GALLEON) {
		if (id < 51) {
			shape = KEEP;
			float row = id < 31 ? 0.0 : 1.0;
			float spacing = row == 0.0 ? 0.079 : 0.124;
			float center = (i - (id < 31 ? 15.0 : 40.5)) * spacing;
			float group = smoothstep(0.141, 0.624, abs(center - 0.16));
			float cluster = exp(-abs(center + 0.37) * 4.18);
			float h = (0.52 * group + 0.58 * cluster + 0.26) * (0.083 + 0.297 * rng);
			float w = spacing * (1.07 + 0.846 * rnd);
			base.x = center + (rnd - 0.5) * 0.051;
			size = vec2(w, h);
			depth = 0.436 + 0.148 * row;
			if (subject == TRAIN || subject == GALLEON) {
				size.y *= subject == TRAIN ? 0.78 : 0.61;
			}
		} else if (id == 51 && subject != GALLEON) {
			shape = AQUEDUCT;
			size = vec2(extent.x * 1.86 + 0.61, rail_height());
			levels = size.x * (1.51 + 0.29 * rng);
			depth = 0.83;
			if (subject == ARCADES) {
				size.y *= 0.53;
			}
		} else if (id < 57 && id > 51 && subject == ARCADES) {
			shape = CATHEDRAL;
			float width = (variant_id % 2 == 0 ? 0.77 : 0.533) * min(1.0, 0.78 * extent.x);
			float x = i - 54.0;
			base.x = x * 0.95 * width;
			size = vec2(width, 0.716 - 0.126 * abs(x) + 0.049 * rnd);
			depth = 0.942;
			if (variant_id >= 4 && id == 54) {
				size = vec2(0.0);
			}
		}
	}
	if (shared_stage) {
		size.y *= 0.533;
		base.y *= 0.533;
	}
	// The last quad is only submitted when a train crosses a different
	// landscape. Its transform matches the wheel centres on the next layer.
	if (id == 78) {
		shape = AQUEDUCT;
		size = vec2(extent.x * 1.86 + 0.61, rail_height());
		base = vec2(0.0);
		if (!lake()) {
			uv.y += UV.y * (0.79 * extent.y / size.y);
		}
		levels = size.x * (1.51 + 0.29 * rng);
		depth = 0.83;
	}
	data = vec4(levels, rng, rnd, depth);
	coord = vec2(2.0 * uv.x, -uv.y);
	aa = vec2(2.0, 1.0) / max(vec2(1.0), size * span * mix(1.0, approach(), depth));
	VERTEX = project_point(base + uv * size, depth) * span;
}

void fragment() {
	vec4 panel = vec4(0.0);
	if (shape == PAVILION) {
		panel = pagoda(coord, data.x, data.y, data.w, aa);
	} else if (shape == MOON_BRIDGE) {
		panel = moon_bridge(coord, aa);
	} else if (shape == GATE) {
		panel = shrine_gate(coord, aa);
	} else if (shape == LAMPS) {
		panel = silk_rope(coord, data.y, aa);
	} else if (shape == TOWER) {
		panel = skyscraper(coord, data.x, data.y, data.w, aa);
	} else if (shape == FREEWAY) {
		panel = viaduct(coord, data.y, aa);
	} else if (shape == CRAG) {
		panel = island(coord, data.y, data.w, subject != BEACON, aa);
	} else if (shape == WATERFALL) {
		panel = cascade(coord, data.y, data.w, aa);
	} else if (shape == BEACON_TOWER) {
		panel = lighthouse(coord, data.y, aa);
	} else if (shape == BEAM) {
		panel = searchlight(coord, data.y);
	} else if (shape == AQUEDUCT) {
		panel = aqueduct(coord, data.x, aa);
		if (!lake()) {
			float sand = 0.091 * sin(coord.x * 17.21) + 0.071 * sin(coord.x * 24.53);
			float foot = subject == DUNES ? smoothstep(-0.163, 0.141, coord.y + sand) : smoothstep(-1.16, 0.27, coord.y);
			panel *= foot;
		}
	} else if (shape == KEEP) {
		panel = keep(coord, data.y, aa);
	} else if (shape == CATHEDRAL) {
		panel = flying_buttress(coord, data.y, aa);
	}
	COLOR = vec4(radiance(panel.rgb * (shared_stage ? 0.619 : 1.0), FRAGCOORD.xy), panel.a);
}
