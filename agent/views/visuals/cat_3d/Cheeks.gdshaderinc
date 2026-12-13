// Deform only the side silhouette so the eyes and mouth remain seated.
uniform bool cheek_fur = false;

void shape_cheeks(inout vec3 point) {
	float cheek = 1.0 - smoothstep(0.08, 0.47, abs(point.y + 0.23));
	float side = smoothstep(0.62, 0.95, abs(point.x));
	float tuft = max(0.0, cos((point.y + 0.16 + 0.016 * point.x) * 26.0));
	point.x *= 1.0 + side * cheek * (0.032 + (0.034 - 0.016 * point.y) * tuft * tuft);
}
