shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D portrait_map : filter_linear, repeat_disable;
uniform float separation = 0.0;
varying vec4 tint;

// The transparent MSAA viewport already carries coverage in RGB. Premultiply only the
// inherited tint so the layer fades correctly without darkening translucent edges twice.
void vertex() {
	tint = vec4(COLOR.rgb * COLOR.a, COLOR.a);
}

void fragment() {
	vec4 scene = texture(TEXTURE, UV);
	if (separation > 0.0) {
		vec4 subject = texture(portrait_map, UV);
		float strength = smoothstep(0.0, 0.36, separation);
		float exposure = 1.0 - smoothstep(0.18, 1.0, separation);
		if (subject.a < 1.0) {
			// Pull the distant field out of focus while holding the subject sharp at the
			// same projection. Only sample the circular aperture during a lens change.
			vec2 aperture = TEXTURE_PIXEL_SIZE * clamp(0.012 / TEXTURE_PIXEL_SIZE.y, 5.0, 15.0);
			vec2 ray = vec2(1.0, 0.0);
			const mat2 turn = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
			vec4 background = scene;
			for (int i = 1; i <= 16; i++) {
				ray = turn * ray;
				background += texture(TEXTURE, UV + aperture * ray * separation * sqrt(float(i) / 16.0));
			}
			subject += background * (exposure * (1.0 - subject.a) / 17.0);
		}
		scene = mix(scene, subject, strength);
	}
	COLOR = scene * tint;
}
