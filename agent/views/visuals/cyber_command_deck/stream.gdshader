shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"

uniform int rows;
uniform int columns;
uniform float span;
uniform bool vertical;
uniform float lifetime;
uniform float travel;
uniform float intensity;
uniform sampler2D coast : filter_linear, repeat_enable;
uniform mat3 orientation;
uniform vec3 outcome_color : source_color;
uniform float whole_radius;
uniform float reveal;
uniform float finale;
uniform vec2 shutter;
uniform vec4 samples[8];

varying vec3 dye;
varying float opacity;

#include "formation.gdshaderinc"

void vertex() {
	if (finale >= 0.1 || reveal < 0.91) {
		vec3 point_tint;
		float strength;
		VERTEX = orbit_point(INSTANCE_ID, UV, point_tint, strength);
		opacity = COLOR.a * strength * (0.21 + 0.79 * smoothstep(26.0, 98.0, whole_radius));
		dye = point_tint;
	} else {
		int row = (INSTANCE_ID / columns) % rows;
		int column = INSTANCE_ID % columns;
		float side = INSTANCE_ID < rows * columns ? -1.0 : 1.0;
		float v = float(row) / float(rows - 1) - 0.5;
		float u = fract((float(column) + 0.13 * v) / float(columns) + travel * 0.115);
		float seed = hash21(vec2(float(INSTANCE_ID), 6.7));
		float strength = 0.0;
		float hot = 0.0;
		float crest = 0.0;
		for (int i = 0; i < 8; i++) {
			vec4 data = samples[i];
			float age = (elapsed - data.x) / lifetime;
			float t = data.z > 0.0 ? age : 1.0 - age;
			float pulse = bell((u - t) * 14.0) * data.y;
			strength += pulse;
			hot += pulse * max(0.0, data.z);
			crest += pulse * bell((u - t) * 39.0);
		}
		float fold = u * 6.45 - travel * 0.92 - 2.08 + side * 0.78;
		float angle = fold + 2.78 * v + 0.14 * sin(0.89 * fold + 6.41 * v);
		float swell = sin(PI * u);
		float chord = 0.25 * sin(fold - 1.26) + 0.13 * sin(1.2 - u * 10.0 + travel * 1.16 + 2.55);
		float depth = cos(angle);
		float zoom = eye / (eye - 0.35 * depth);
		float y = chord + sin(angle) * (0.18 + 0.22 * u) * (0.68 + 0.38 * swell);
		float x = mix(0.89, span, u) + (0.09 * v + 0.06) * depth;
		y += v * 0.30 + 0.047 * sin(u * 14.0 + 2.0 * v + travel) * v;
		// A small fraction of the sheet peels off into free sparks as the
		// signal travels past. Anchor each deviation to the particle itself.
		float spark = smoothstep(0.936, 0.99, seed);
		float swirl = 24.0 * u + 23.0 * seed + v * 41.0 + travel;
		float lift = (0.07 + 0.11 * strength) * spark * swell;
		float pulse = 0.35 + 0.82 * strength + 0.23 * crest;
		y = (y + lift * sin(swirl)) * zoom;
		x += lift * cos(swirl);
		y += 0.009 * crest * sin(angle);
		float outer = smoothstep(0.33, 0.51, abs(v));
		float scale = clamp(radius_px / 205.0, 0.54, 1.86);
		float size_px = (0.78 + 0.11 * depth + 0.23 * outer + 0.38 * strength + 0.10 * crest + spark * 0.18) * scale * zoom;
		vec2 path = vec2(x * side, y);
		if (vertical) {
			float offset = 1.19 - 0.68 * smoothstep(0.34, 0.95, u);
			float spread = 0.68 + 0.74 * smoothstep(0.22, 0.68, u);
			path = vec2(offset * side + spread * y, side * x);
			size_px *= 0.84;
		}
		VERTEX = path * radius_px + (UV - 0.5) * 7.0 * size_px;
		float fade = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.57, 0.96, u));
		float lum = (0.43 + 0.41 * seed + 0.11 * depth) * (0.66 + outer * 0.48);
		lum *= 1.0 - spark * 0.42;
		float envelope = smoothstep(0.91, 1.0, reveal) * (1.0 - smoothstep(0.0, 0.1, finale));
		opacity = COLOR.a * intensity * envelope * fade * lum * min(1.32, pulse);
		opacity *= 0.43 + 0.57 * smoothstep(28.0, 100.0, radius_px);
		dye = mix(cold, beam, clamp(0.45 + 0.68 * v + 0.32 * depth, 0.0, 1.0));
		dye = mix(dye, signal_color, clamp(hot * 1.08 + smoothstep(0.456, 0.50, v) * 0.64, 0.0, 1.0));
		if (!light_theme) {
			dye = mix(dye, vec3(1.0), min(0.47, crest * (0.18 + 0.58 * spark)));
		}
	}
}

void fragment() {
	float dist = length(UV - 0.5);
	float core = bell(dist * 8.4);
	float mist = bell(dist * 3.65);
	COLOR = expose(dye * (core + 0.21 * mist)) * opacity;
}
