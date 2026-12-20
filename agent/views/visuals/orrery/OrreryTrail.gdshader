shader_type canvas_item;

varying float across;
varying float along;

void vertex() {
	// A single strip follows the quadratic subcurve from tail to head.
	along = VERTEX.x;
	across = VERTEX.y;
	vec2 control = INSTANCE_CUSTOM.xy;
	// The tip is the instance origin, so the last vertex pair always straddles the curve.
	vec2 tail = INSTANCE_CUSTOM.zw;
	vec2 tangent = mix(control - tail, -control, along);
	vec2 normal = vec2(-tangent.y, tangent.x) / max(length(tangent), 0.0001);
	float u = 1.0 - along;
	VERTEX = u * u * tail + 2.0 * along * u * control + across * normal;
}

void fragment() {
	// Integrate a one-pixel edge across the strip, keeping the head's original width.
	float px = max(length(vec2(dFdx(across), dFdy(across))), 0.001);
	float coverage = clamp((1.0 - abs(across)) / px, 0.0, 1.0);
	// Concentrate contrast at the moving end of the existing strip.
	float tip = smoothstep(0.76, 0.98, along);
	float wake = smoothstep(0.0, 0.92, along);
	COLOR.a *= coverage * wake * mix(0.82, 1.55, tip);
}
