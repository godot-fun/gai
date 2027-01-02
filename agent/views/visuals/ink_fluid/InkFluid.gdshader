shader_type canvas_item;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform sampler2D field_tex : repeat_disable, filter_linear;
uniform float activity;
uniform float failure_tint;
uniform vec2 fault_position;
uniform vec4 answer_color : source_color;
uniform vec4 thought_color : source_color;
uniform vec4 error_color : source_color;
uniform bool daylight;

float grain(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float density_at(vec2 p) {
	return dot(texture(field_tex, p).rg, vec2(1.0));
}

void fragment() {
	vec4 base = protected_ui(SCREEN_UV);
	vec3 pigment = texture(field_tex, UV).rgb;
	float dye = pigment.r + pigment.g;
	float hue = pigment.r / max(dye, 0.0001);
	float density = 1.0 - exp(-4.8 * dye);
	vec2 dx = vec2(1.0, 0.0) / vec2(textureSize(field_tex, 0));
	vec2 dy = vec2(0.0, 1.0) / vec2(textureSize(field_tex, 0));
	vec2 gradient = vec2(density_at(UV + dx) - density_at(UV - dx), density_at(UV + dy) - density_at(UV - dy));
	float edge = 0.5 * length(gradient) / max(dx.x, dy.y);
	float silk = 1.0 - exp(-0.044 * edge);
	float dust = grain(FRAGCOORD.xy);
	float span = min(1.0 / SCREEN_PIXEL_SIZE.x, 1.0 / SCREEN_PIXEL_SIZE.y);
	// A narrow seam in the wash, widened just enough to resolve at small sizes.
	float vein = (dye - 0.15) / (0.003 + edge * max(0.00072, 0.78 / span));
	float gold = exp(-vein * vein) * smoothstep(8.0, 37.0, edge) * (0.84 + 0.16 * dust);
	float flakes = smoothstep(0.975, 1.0, dust) * smoothstep(0.008, 0.09, pigment.b);
	gold = max(gold, flakes + (1.0 - flakes) * smoothstep(0.03, 0.24, pigment.b) * silk * dust);
	hue = mix(hue, 0.42, 0.58 * (1.0 - density));
	vec3 ink = mix(thought_color.rgb, answer_color.rgb, hue);
	vec2 delta = (UV - fault_position) / (SCREEN_PIXEL_SIZE * span);
	ink = mix(ink, error_color.rgb, failure_tint * exp(-22.0 * dot(delta, delta)));
	vec3 leaf = daylight ? vec3(0.74, 0.44, 0.12) : vec3(1.0, 0.81, 0.47);
	float crest = smoothstep(-0.1, 0.12, dot(gradient, vec2(0.6, 0.8)));
	leaf *= mix(0.78, 1.16, crest);
	vec3 color;
	if (daylight) {
		color = base.rgb * mix(vec3(1.0), ink * (1.0 - 0.72 * density), density * 0.86 + 0.14 * silk);
	} else {
		vec3 light = mix(ink, vec3(0.88, 1.0, 1.0), (0.3 + 0.52 * crest) * silk);
		color = base.rgb + (1.0 - base.rgb) * light * (density * 0.8 + 0.2 * silk - 0.29 * smoothstep(0.33, 0.92, dye));
	}
	color = mix(color, leaf, gold);
	color += (dust - 0.5) * density * 0.05;
	COLOR = vec4(color, COLOR.a * (1.0 - base.a) * smoothstep(0.0, 1.0, activity));
}
