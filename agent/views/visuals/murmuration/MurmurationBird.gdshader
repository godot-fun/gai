shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/murmuration/MurmurationPaper.gdshaderinc"

uniform sampler2D birds : filter_linear, repeat_disable;
uniform vec2 grid;
uniform bool ink;

varying flat vec2 tile;
varying flat vec2 visibility;

void vertex() {
	float index = float(INSTANCE_ID);
	tile = vec2(mod(index, grid.x), floor(index / grid.x));
	visibility = vec2(COLOR.a, INSTANCE_CUSTOM.y);
	VERTEX = (UV * 2.0 - 1.0) * 1.13;
}

// Integrate over the pixel footprint inside one cell. A rotated grid of taps
// keeps the moving thin primaries visible when the model spans only a few pixels.
void fragment() {
	vec2 uv = (tile + UV) / grid;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 a = 0.375 * dx + 0.125 * dy;
	vec2 b = 0.125 * dx - 0.375 * dy;
	vec4 bird = (texture(birds, uv - a) + texture(birds, uv + a)
			+ texture(birds, uv - b) + texture(birds, uv + b)) * 0.25;
	if (!ink) {
		vec4 mist = vec4(0.0);
		for (int i = 0; i < 12; i++) {
			float theta = 2.399963 * float(i);
			vec2 shift = vec2(cos(theta), sin(theta)) * sqrt(float(i) + 0.5) * 0.014;
			mist += texture(birds, uv + shift / grid);
		}
		bird += mist * ((0.012 + 0.009 * visibility.y) * (1.0 - 0.88 * bird.a));
	}
	COLOR = bird * (visibility.x * clearance(SCREEN_UV));
}
