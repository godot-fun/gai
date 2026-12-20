shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixThunder.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
uniform float atlas_grid = 16.0;
uniform float flicker_time = 0.0;
uniform float energy : hint_range(0.0, 1.0) = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;

uniform vec4 focus;
uniform vec4 wind;
uniform vec4 pearl;
varying vec3 current;

varying flat vec4 trail;
varying flat float lane;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	trail = INSTANCE_CUSTOM;
	lane = float(INSTANCE_ID);
	vec2 position = (MODEL_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xy;
	vec2 d = (position - wind.xy) / max(1.0, wind.z);
	float force = exp2(-dot(d,d) * 1.55) * wind.w;
	float influence = 1.0 - trail.y;
	float bend = force * (d.x + 0.62 * d.y) * wind.z * influence;
	VERTEX.x += bend / max(length(MODEL_MATRIX[0].xy), 0.01);
	position.x += bend;
	float hush = focus.w * (1.0 - smoothstep(0.18, 0.40, distance(position, focus.xy) / max(focus.z, 1.0)));
	float radius = distance(position, pearl.xy) / max(pearl.z, 1.0);
	float glow = (1.0 - smoothstep(0.34, 1.85, radius)) * pearl.w * influence;
	current = vec3(max(force, hush) * influence, lightning_light(position), glow);
}

void fragment() {
	// The quad advances in whole rows. Keep the glyph identity tied to the screen
	// while the luminous front passes continuously from one row to the next.
	float rows = trail.x;
	float highlight = trail.y;
	float depth = clamp((rows - 16.0) / 24.0, 0.0, 1.0);
	float pos = (1.0 - UV.y) * rows;
	float row = floor(pos);
	float distance_back = row - 1.0 + fract(trail.z);
	float front = 1.0 - smoothstep(0.0, 1.08, abs(distance_back));
	float age = max(distance_back, 0.0);
	float tail = 1.0 - smoothstep(0.0, rows - 1.0, age);
	float reveal = smoothstep(-1.0, -0.08, distance_back);
	vec2 key = vec2(lane + 1.0, floor(trail.z) - row);
	float noise = hash21(key);
	// Separate clocks prevent the whole curtain from blinking on the same frame.
	float tick = floor(flicker_time * (0.45 + 2.6 * noise) + noise * 13.0);
	float index = floor(hash21(key + vec2(mod(tick, 256.0) * 0.71, noise * 31.0)) * atlas_grid * atlas_grid);
	vec2 tile = vec2(mod(index, atlas_grid), floor(index / atlas_grid));

	vec2 local = vec2((UV.x - 0.5) * 1.2, 0.5 - fract(pos));
	if (trail.w > 2.5) {
		local.x += sin(flicker_time * 36.0 + row) * 0.12 * highlight;
	}
	vec2 uv = local * mix(1.18, 0.98, depth);
	// Bound both samples to this tile. Explicit LOD avoids seams where the rows wrap.
	vec2 atlas_uv = (tile + 0.5 + clamp(uv, vec2(-0.41), vec2(0.41))) / atlas_grid;
	float ink = smoothstep(0.06, 0.82, textureLod(glyph_atlas, atlas_uv, 0.0).a);
	float bloom = textureLod(glyph_atlas, atlas_uv, 2.0).a;
	float mask = 1.0 - smoothstep(0.32, 0.42, max(abs(uv.x), abs(uv.y)));
	float wake = exp2(-age * 0.52);
	float brightness = mix(0.36, 0.82, depth) * (0.74 + noise * 0.35);
	float body = mix(brightness, 0.97, highlight) * (0.68 + energy * 0.27);
	body *= tail * (0.56 + 0.44 * wake);
	// A secondary pulse catches scattered glyphs as reasoning builds.
	float pulse = fract(age * 0.075 + flicker_time * 0.68 + lane * 0.381966);
	float glint = smoothstep(0.78, 1.0, 1.0 - abs(pulse * 2.0 - 1.0)) * smoothstep(0.32, 0.85, noise) * energy * tail;
	body += glint * 0.35;
	body *= 1.0 + 0.32 * light_mode;
	float alpha = mix(body, 0.82 + depth * 0.18, front) * ink;
	alpha += bloom * (0.14 + 0.48 * wake + 0.28 * highlight) * tail * (1.0 - light_mode);
	alpha *= mask * reveal;
	// Narrow phosphor glow around the moving tip, never a full-screen wash.
	vec2 tip = vec2(local.x, distance_back - local.y);
	float halo = exp2(-dot(tip, tip) * 8.0) * (0.11 + 0.14 * depth + 0.12 * highlight);
	vec3 tint = COLOR.rgb;
	float far_layer = (1.0 - depth) * (1.0 - highlight);
	tint = mix(tint, tint.rbg, 0.42 * far_layer);
	tint = mix(tint, vec3(0.69, 1.0, 0.90), glint * 0.57 * (1.0 - light_mode));
	tint = mix(tint, vec3(0.40, 0.83, 1.0), current.y * 0.84);
	tint = mix(tint, vec3(1.0, 0.74, 0.24) * (1.0 - light_mode * 0.46), current.z);
	alpha *= 1.0 + current.y * 0.6;
	vec3 core = mix(vec3(0.88, 1.0, 0.97), tint * 0.53, light_mode);
	vec3 rgb = mix(tint, core, front * (0.25 + 0.75 * ink));
	alpha += halo * (1.0 - light_mode) * (1.0 - smoothstep(0.44, 0.60, abs(local.x)));
	COLOR = vec4(rgb, min(alpha, 1.0) * COLOR.a * (1.0 - 0.94 * current.x));
	COLOR.a *= (1.0 - smoothstep(0.30, 0.92, current.z)) * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE);
}
