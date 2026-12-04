// One orbiting streak of golden light. The quad is shaped like a spindle: the visible
// width grows from a point at the tail to its widest in the middle and tapers back to a
// point at the head, so each ray reads as a spark rather than a rectangle.
shader_type canvas_item;
render_mode blend_add, unshaded;

void fragment() {
	float x = clamp(UV.x, 0.0, 1.0);
	// 0 at both ends, 1 in the middle: the longitudinal envelope of a spindle.
	float taper = sin(x * PI);
	if (taper <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		// Narrow the cross-section towards both tips.
		float cross_section = max(pow(taper, 0.6), 0.06);
		float q = (UV.y * 2.0 - 1.0) / cross_section;
		float across = exp(-q * q * 2.6);
		// Brightness peaks in the middle and falls off to both points.
		float along = pow(taper, 0.9);
		// A slight warm core makes the centre of each spark hotter than its tips.
		vec3 color = COLOR.rgb * (0.85 + 0.35 * taper);
		COLOR = vec4(color * across * along * COLOR.a, 1.0);
	}
}
