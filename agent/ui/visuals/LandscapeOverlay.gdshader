shader_type canvas_item;
render_mode unshaded;

// Lays a full-screen landscape painting over the chat. The alpha follows the painting's own
// brightness: the bright sky keeps its colour, while the near-black ridge, foreground and night sky
// stay see-through, so the transcript text, the sidebar and the toolbar icons behind the overlay are
// still readable.
//
// The landscape effects draw into one opaque buffer and used to lay it down at a single alpha, which
// made a full-window painting read like a photo behind a dark filter. Weighting that alpha by
// brightness keeps the same single compositing pass and the same colours where the picture is
// bright, but lets the application show through wherever the sketch is nearly black.

uniform float dark_alpha : hint_range(0.0, 1.0) = 0.34;
uniform float bright_alpha : hint_range(0.0, 1.0) = 0.76;
// Brightness at which the overlay is fully dark_alpha and fully bright_alpha.
uniform float dark_level : hint_range(0.0, 1.0) = 0.02;
uniform float bright_level : hint_range(0.0, 1.0) = 0.30;

void fragment() {
	vec4 picture = texture(TEXTURE, UV);
	float brightness = max(max(picture.r, picture.g), picture.b);
	COLOR = vec4(picture.rgb, mix(dark_alpha, bright_alpha, smoothstep(dark_level, bright_level, brightness)));
}
