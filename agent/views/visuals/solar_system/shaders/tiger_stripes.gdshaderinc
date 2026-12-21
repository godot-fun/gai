// The fractured terrain, vents, and ice grains all use this fault map.
// Polar coordinates are unnecessary here because the active area is small.
const float FAULT_GAP = 0.237;

float bend_fault(float x) {
	return 0.115 * x + 0.023 * sin(14.3 * x) + 0.008 * sin(39.0 * x + 1.3) + 0.0037 * sin(94.0 * x - 0.4);
}

float fault_distance(vec3 p) {
	float lane = clamp(round((p.z - bend_fault(p.x)) / FAULT_GAP + 1.5), 0.0, 3.0);
	return abs(p.z - bend_fault(p.x) - (lane - 1.5) * FAULT_GAP);
}

float polar_cap(vec3 p) {
	return smoothstep(0.69, 0.86, -p.y) * (1.0 - smoothstep(0.39, 0.61, abs(p.x)));
}
