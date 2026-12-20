shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// The backbuffer stays on the GPU. Leave high-contrast strokes and a little space
// around them clear, while allowing the light to reach full intensity on flat surfaces.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D caption : filter_linear, repeat_disable;
uniform vec2 canvas_size;
uniform vec2 caption_center;
uniform float line_step;
uniform float caption_opacity;
varying flat vec2 anchor_px;
varying flat vec2 canvas_scale;
varying flat float fade;

float contrast(vec3 a, vec3 b) {
	vec3 d = abs(a - b);
	return max(d.r, max(d.g, d.b));
}

float line_contrast(vec2 center, vec2 step_px) {
	vec3 lo = vec3(1.0);
	vec3 hi = vec3(0.0);
	for (int x = -2; x <= 2; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 loc = center + vec2(float(x), float(y)) * step_px;
			vec3 ink = textureLod(page, loc, 2.1).rgb;
			lo = min(lo, ink);
			hi = max(hi, ink);
		}
	}
	return contrast(lo, hi);
}

// Sample only the small area a caption could occupy. Pick one baseline for the
// whole name, preferring the center unless another is substantially clearer.
float caption_shift(float width) {
	if (line_step <= 0.0) {
		return 0.0;
	}
	vec2 px = 1.0 / vec2(textureSize(page, 0));
	vec2 center = anchor_px * px;
	vec2 tap = vec2(width * 0.18, line_step * 0.24) * px * canvas_scale;
	float here = line_contrast(center, tap);
	if (here < 0.062) {
		return 0.0;
	}
	vec2 shift = vec2(0.0, line_step * px.y * canvas_scale.y);
	float above = line_contrast(center - shift, tap);
	float below = line_contrast(center + shift, tap);
	return min(above, below) < here * 0.64 ? (above <= below ? -line_step : line_step) : 0.0;
}

void vertex() {
	mat4 transform = CANVAS_MATRIX * MODEL_MATRIX;
	anchor_px = (transform * vec4(caption_center, 0.0, 1.0)).xy;
	canvas_scale = vec2(length(transform[0].xy), length(transform[1].xy));
	fade = COLOR.a;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 tap = SCREEN_PIXEL_SIZE * 3.25;
	vec3 center = textureLod(page, uv, 0.0).rgb;
	vec3 local = textureLod(page, uv, 2.1).rgb;
	vec3 broad = textureLod(page, uv, 4.8).rgb;
	vec3 left = textureLod(page, uv - tap, 2.5).rgb;
	vec3 right = textureLod(page, uv + tap, 2.5).rgb;
	vec3 top = textureLod(page, uv + vec2(tap.x, -tap.y), 2.5).rgb;
	vec3 bottom = textureLod(page, uv + vec2(-tap.x, tap.y), 2.5).rgb;
	float edge = max(contrast(left, right), contrast(top, bottom));
	edge = max(edge, max(contrast(local, broad), contrast(center, local)));
	// A second, softer falloff across several glyphs keeps a bright patch
	// from flashing in the gaps between words as it passes under a paragraph.
	vec2 air = SCREEN_PIXEL_SIZE * vec2(7.2, 5.8);
	vec3 northwest = textureLod(page, uv - air, 3.72).rgb;
	vec3 southeast = textureLod(page, uv + air, 3.72).rgb;
	vec3 northeast = textureLod(page, uv + vec2(air.x, -air.y), 3.72).rgb;
	vec3 southwest = textureLod(page, uv + vec2(-air.x, air.y), 3.72).rgb;
	vec3 avg = (northwest + southeast + northeast + southwest) * 0.25;
	float text = max(contrast(northwest, southeast), contrast(northeast, southwest));
	float paragraph = max(contrast(avg, center), contrast(avg, broad));
	float room = 1.0 / (1.0 + 8.6 * text + 11.3 * paragraph);
	float clear = 0.024 + 0.976 * room / (1.0 + pow(edge * 14.0, 1.43));
	COLOR.a *= clear;
	COLOR.rgb *= COLOR.a;
	if (caption_opacity > 0.0) {
		vec2 size = vec2(textureSize(caption, 0));
		vec2 delta = UV * canvas_size - floor(caption_center - size * 0.5);
		if (delta.x >= 0.0 && delta.x < size.x && delta.y >= -line_step && delta.y < size.y + line_step) {
			delta.y -= caption_shift(size.x);
			if (delta.y >= 0.0 && delta.y < size.y) {
				vec4 label = texture(caption, delta / size) * (caption_opacity * fade);
				COLOR = COLOR * (1.0 - label.a) + label;
			}
		}
	}
}
