shader_type canvas_item;

// RichTextLabel's [bgcolor] has no corner radius. Rounding each wrapped rectangle
// here keeps inline code in the native text flow for wrapping, selection and copy.
// Fenced code blocks use StyleBoxFlat backgrounds and do not need this effect.
//
// MarkdownHelper sets both parameters per label on the shared material. The shader
// sees the whole label, so MarkdownParser.add_code_background() and code_fill must
// use the same MarkdownStyle.inline_code_surface() color. Keep other fills distinct
// from it in both themes or their corners may be rounded too.
instance uniform vec4 code_fill : source_color;
instance uniform float corner_radius;
varying flat float is_code_fill;

void vertex() {
	// Allow for the 8-bit rounding when the theme color is serialized to BBCode.
	is_code_fill = distance(COLOR.rgb, code_fill.rgb) < 0.006 ? 1.0 : 0.0;
}

void fragment() {
	if (is_code_fill > 0.5) {
		// Convert UV distances to pixels so short and long runs have the same radius.
		vec2 pixels = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(0.0001));
		float d = length(max(vec2(corner_radius) - pixels, vec2(0.0)));
		COLOR.a *= 1.0 - smoothstep(corner_radius - 0.5, corner_radius + 0.5, d);
	}
}
