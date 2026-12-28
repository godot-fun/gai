shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/murmuration/MurmurationPaper.gdshaderinc"

uniform vec2 footprint;
uniform vec2 margin;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	// Match the downsample filter to the physical pixel footprint. At 2x
	// the four bilinear taps form a separable, energy-preserving tent.
	vec4 birds;
	if (footprint.x > 1.1) {
		vec2 d = mix(0.245, 0.316, smoothstep(1.5, 2.0, footprint.x)) * footprint * TEXTURE_PIXEL_SIZE;
		birds = 0.25 * (texture(TEXTURE, UV + d) + texture(TEXTURE, UV - d)
			+ texture(TEXTURE, UV + vec2(d.x, -d.y)) + texture(TEXTURE, UV - vec2(d.x, -d.y)));
	} else {
		birds = texture(TEXTURE, UV);
	}
	if (birds.a > 0.0) {
		birds *= clearance(SCREEN_UV);
	}
	COLOR = birds * (opacity * smoothstep(margin.x, margin.y, UV.y));
}
