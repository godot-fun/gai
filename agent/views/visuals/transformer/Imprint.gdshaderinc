// Plate rectangles contain a pixel centre and a size. The renderer performs
// the same shaping for a single CJK stroke, a long word and a whole reply.
uniform sampler2D plate : filter_linear, repeat_disable;
uniform vec4 letter[14];
uniform vec4 word;
uniform vec4 reply;
uniform float font_px;

vec3 cast_type(vec4 rect, vec2 seed) {
	vec2 xy = seed - 0.5;
	float coverage = 0.0;
	// Keep the sample stable over time. Rejection sampling gives thin strokes
	// enough grains without a list of glyph outlines or a readback.
	for (int i = 0; i < 5; i++) {
		vec2 uv = (rect.xy + xy*rect.zw)/vec2(textureSize(plate,0));
		coverage = textureLod(plate,uv,0.0).a;
		if (coverage > 0.32 || i == 4) { break; }
		xy = fract(xy + vec2(1.254877666,1.06984029)) - 0.5;
	}
	return vec3(xy*rect.zw, coverage);
}
