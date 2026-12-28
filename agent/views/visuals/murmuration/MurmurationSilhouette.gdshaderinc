// Unit swift in its direction of travel. Used in both the distant flock and
// the much smaller group that rides the air displaced by a moving pointer.
float silhouette(vec2 p, vec4 shape, vec2 wingspan, bool paper) {
	float y = abs(p.y);
	float span = min(0.98, shape.x * (1.0 + wingspan.x * sign(p.y)));
	float f = min(1.0, y / span);
	float arch = 0.05 + 0.21 * f - (0.643 + wingspan.y) * f * f * f;
	float chord = 0.156 * (1.0 - f * f * 0.91);
	float wing = max((abs(p.x - arch) - chord) * 0.81, y - span);
	float body = length(vec2(0.354 * (p.x - 0.058), p.y)) - 0.116;
	// A forked tail separates from the body as the small birds come forward.
	float fork = clamp((-p.x - 0.149) * 3.1, 0.0, 1.0);
	float tail = abs(y - 0.098 * fork * fork) - (0.072 - 0.051 * fork);
	tail = max(tail, abs(p.x + 0.302) - 0.168);
	float edge = min(wing, min(body, tail));
	float aa = shape.y;
	float mask = 1.0 - smoothstep(-aa, aa, edge);
	float glow = max(0.0, 1.0 - dot(p, p));
	glow *= glow * (paper ? 0.07 : 0.23) * shape.z;
	return mask + (1.0 - mask) * glow;
}
