shader_type canvas_item;

// RichTextLabel draws a separate background rectangle for each wrapped run.
// Only round that fill. Glyphs, selections and inline images keep their native edges.
instance uniform vec4 code_fill : source_color;
instance uniform float corner_radius;
varying flat float is_code_fill;

void vertex() {
	// BBCode colors are rounded to eight bits per channel.
	is_code_fill = distance(COLOR.rgb, code_fill.rgb) < 0.006 ? 1.0 : 0.0;
}

void fragment() {
	if (is_code_fill > 0.5) {
		vec2 pixels = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(0.0001));
		float d = length(max(vec2(corner_radius) - pixels, vec2(0.0)));
		COLOR.a *= 1.0 - smoothstep(corner_radius - 0.5, corner_radius + 0.5, d);
	}
}
