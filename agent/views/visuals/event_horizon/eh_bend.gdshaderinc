// A continuous displacement field shared by the inverse screen lookup
// and the forward projection of a letter just leaving the glass.
float glass_rect(vec2 point, vec2 extent) {
	vec2 inside = min(point, 1.0 - point) * extent;
	return min(inside.x, inside.y);
}

vec2 glass_bend(vec2 uv, vec2 extent) {
	float phase = u_glass.z;
	float seed = u_glass.w * EH_TAU;
	vec2 d = (uv - u_bh_uv) * extent;
	float radius = length(d);
	vec2 normal = d / max(0.0001, radius);
	vec2 tangent = vec2(-normal.y, normal.x);
	vec2 box = 2.0 * uv - 1.0;
	vec2 pins = max(vec2(0.0), 1.0 - box.yx * box.yx);
	float rim = glass_rect(uv, extent);
	float center_weight = smoothstep(0.0, 0.31, rim);
	float range = 1.0 / (1.0 + 6.2 * radius * radius);
	// Long sides deflect further than the anchored corners. A second
	// crest follows the first through the sheet as the camera banks.
	float slant = dot(normal, vec2(cos(seed + 0.54), sin(seed + 0.54)));
	float curl = 0.073 * sin(10.0 * phase - radius * 5.0 + seed) - 0.207;
	float wave = exp(-30.0 * pow(abs(radius + phase * 2.0 - 1.77), 2.0));
	vec2 bend = d * (0.026 + 0.37 * range + 0.042 * wave);
	bend += normal * (0.047 + 0.036 * slant) * smoothstep(0.0, 0.55, radius);
	float valley = dot(normal, vec2(cos(seed + 3.12), sin(seed + 3.12)));
	bend += normal * (0.077 * smoothstep(0.71, 1.0, valley) - 0.02 * sin(4.0 * atan(d.y,d.x + 1e-5) + phase * 4.0 + seed)) * smoothstep(0.0, 0.64, radius);
	bend *= pins;
	bend += tangent * (curl * (0.58 + 0.42 * slant) * center_weight * radius * range * 2.4);
	return bend;
}
