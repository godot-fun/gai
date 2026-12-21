shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/ink_brush.gdshaderinc"

// Negative while the slot is open. Release spreads the ink under the text.
uniform float dry = -1.0;
uniform float label_end;
uniform float action;

void fragment() {
	vec2 size = 1.0 / fwidth(UV);
	vec2 point = UV * size;
	float depth = paper_depth(point, size);
	float px = 1.0 / size.y;
	float aspect = size.x * px;
	float x = UV.x * aspect;
	float wet = pigment(vec2(x * 3.6, UV.y * 6.0));
	float fiber = noise_ink(vec2(x * 8.0, UV.y * 96.0));
	vec3 tint = mix(accent.rgb, mineral.rgb, wet);
	vec3 gold = ink_gold();
	float opacity;
	vec3 color;
	if (dry < 0.0) {
		// A loaded brush touches down on the left and lifts into dry fibers.
		float flow = 0.027 * sin(x * 2.0 - seconds * 2.1);
		float curve = (UV.x - 0.5) * 0.094 + flow;
		float d = abs(UV.y - 0.5 + curve + (wet - 0.5) * 0.13);
		float tip = smoothstep(0.026, 0.086, UV.x) * (1.0 - smoothstep(0.26, 0.98, UV.x));
		float edge = (0.041 + 0.054 * wet + 0.074 * fiber) * tip;
		float body = 1.0 - smoothstep(edge * 0.47, edge + px * 1.8, d);
		float rim = 1.0 - smoothstep(0.0, 1.9, depth);
		float glint = exp(-34.0 * abs(UV.y - 0.54 + curve)) * smoothstep(0.01, 0.32, tip);
		color = mix(tint, gold, glint);
		opacity = 0.07 + 0.10 * wet + 0.48 * rim + body * (0.16 + 0.68 * fiber) + glint * 0.34;
	} else {
		// Fixed, overlapping scales of paper grain guide two wet fronts. The
		// faster one wicks along the bottom of the row, slowing at the ends.
		float dx = (UV.x - origin) * aspect;
		float span = max(origin, 1.0 - origin) * aspect;
		float cloud = pigment(vec2(1.76 * x + 1.27 * UV.y, 1.76 * UV.y - 1.27 * x) + origin * 7.0);
		float wick = pigment(vec2(3.9 * x + 1.5 * cloud, 4.2 * UV.y + 1.2 * wet) + 2.4);
		float bleed = (cloud - 0.5) * 0.49 + (wet - 0.5) * 0.22 + (wick - 0.5) * 0.28;

		// Measure the gap after the title in row heights. As the ridge rises
		// on a crowded row, let the stroke at its foot thin out.
		float tight = 1.0 - smoothstep(1.05, 2.0, (size.x - action - label_end) * px);
		float taper = tight * smoothstep(0.0, 0.32, dry);
		float level = 0.88 + 0.035 * sin(3.2 * x + 1.6) + 0.20 * bleed;
		level = mix(level, 0.94, 0.5 * taper);
		float age = dry - 0.55 * pow(abs(dx) / span, 1.40) * (1.0 + 0.63 * bleed);
		float height = (level - UV.y) / (0.157 + 0.19 * bleed);
		float flow = age - 0.28 * height * height + 0.23 * bleed;
		float stroke = smoothstep(-0.105, 0.049, flow) * (1.0 - smoothstep(0.035, 0.65, age - 0.47 * bleed));
		float rim = exp(-abs(flow + 0.005) * 39.0) * (1.0 - smoothstep(0.11, 0.45, age));
		float glint = exp(-abs(flow - 0.028 + 0.12 * bleed) * 44.0) * (1.0 - smoothstep(0.04, 0.42, age));

		// Ink pools at the release point. A veil of clear water leads a
		// darker, irregular tide line into the space beyond the title.
		float room = smoothstep(0.0, 0.91, (point.x - label_end) * px);
		room *= smoothstep(0.0, 0.65, (size.x - point.x - action) * px);
		float base = smoothstep(0.685 + 0.024 * cloud, 0.796 + 0.12 * bleed, UV.y - 0.081 * taper);
		float crest = level - 0.057 + 0.064 * sin(6.2 * x + 0.88);
		vec2 offset = vec2(dx * 0.87 + 0.146 * sin(UV.y * 5.1 + 2.1), (crest - UV.y) * 1.94);
		float r = length(offset) * (1.0 - 0.67 * bleed);
		float flood = sqrt(dry * 1.62) - r + 1.04 * bleed;

		// Bend the same wet front into a low ridge. Turn the smaller peak
		// inward at either edge and keep both slopes below the lettering.
		float bloom = room;
		if (tight > 0.0) {
			float peak = x - clamp(origin * aspect, 0.73, aspect - 0.73);
			peak *= origin > 0.5 ? -1.0 : 1.0;
			float slope = min(1.26 * abs(peak + 0.07), 0.32 + 1.30 * abs(peak - 0.37));
			float rise = sqrt(1.0 - pow(1.0 - dry, 3.0));
			float ridge = rise - slope - 4.0 * max(0.0, 0.93 - UV.y) + 1.1 * bleed + 0.12 * (wick - 0.5);
			flood = mix(flood, ridge, smoothstep(0.0, 0.6, tight));
			bloom = mix(room, smoothstep(0.69, 0.73, UV.y), tight);
		}

		float water = smoothstep(-0.23, 0.12, flood);
		float pool = smoothstep(-0.061, 0.18, flood) * (1.0 - smoothstep(0.15, 0.89, flood));
		float trace = exp(-abs(flood - 0.039) * 13.0);
		float bank = exp(-abs(flood - 0.18 + 0.16 * bleed) * 27.0);
		float mist = exp(-abs(UV.y - 0.092 + 0.38 * bleed) * 12.0);
		mist *= 1.0 - smoothstep(0.17, 0.313, UV.y);
		mist *= smoothstep(-0.08, 0.23, age + bleed) * (1.0 - smoothstep(0.13, 0.52, age));
		float body = 0.15 * water + 0.44 * pool + 0.29 * trace + 0.15 * bank;
		// Little offshoots climb the grain where the advancing stroke finds blank paper.
		float branch = age - 0.38 * pow(abs(level - UV.y) / 0.35, 1.8) + bleed;
		float seep = smoothstep(-0.08, 0.09, branch) * (1.0 - smoothstep(0.05, 0.42, age)) * room * (1.0 - tight);
		float wash = max((0.79 * stroke + 0.36 * rim) * base, body * bloom);
		wash += 0.71 * body * base * (1.0 - room) * (1.0 - wash);
		wash += 0.41 * seep * (1.0 - water) + 0.48 * mist * (0.22 + 1.39 * cloud);
		float vein = abs(UV.y - level + 0.06 + 0.02 * sin(6.2 * x + age * 7.1) + 0.10 * bleed);
		float hair = (1.0 - smoothstep(0.0, 1.62 * px, vein)) * stroke * (1.0 - room);
		float contour = (0.59 + 0.21 * tight) * bank * bloom;
		float foil = min(1.0, (1.05 * glint + 0.81 * hair) * base + contour) * (0.39 + 0.61 * wick);
		vec3 deep = night ? mix(tint, accent.rgb, 0.32) * 0.91 : mix(0.44 * tint, vec3(0.025, 0.09, 0.16), 0.37);
		color = mix(tint, deep, min(1.0, wash + 0.58 * trace + 0.19 * wet));
		color = mix(color, gold, foil);
		float grain = 0.34 + 0.41 * wet + 0.53 * wick + 0.16 * fiber;
		float edge = smoothstep(0.0, 0.059 + 0.086 * wet, depth * px) * smoothstep(0.0, 0.32, min(x, aspect - x));
		float release = smoothstep(0.0, 0.05, dry) * (1.0 - smoothstep(0.43 + 0.47 * bleed, 1.0, dry));
		opacity = release * edge * (grain * wash + 0.44 * foil);
	}
	COLOR = vec4(color, COLOR.a * min(1.0, opacity) * smoothstep(-0.5, 0.5, depth));
}
