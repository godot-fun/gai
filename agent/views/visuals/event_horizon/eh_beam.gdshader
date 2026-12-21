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
		// The leading edge is hot, the trailing gas cools to a deeper hue.
		float tip = 1.0 - abs(x - 0.73) * 3.7;
		float head = max(tip, 0.0) * across;
		vec3 color = COLOR.rgb * mix(vec3(0.74, 0.30, 0.44), vec3(1.0), x);
		color += (COLOR.rgb + vec3(0.24)) * head * head * 0.95;
		COLOR = vec4(color * across * along * COLOR.a, 1.0);
	}
}
