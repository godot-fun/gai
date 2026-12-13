// Deform only the side silhouette so the eyes and mouth remain seated.
uniform vec3 expression; // smile, open jaw, resting on paws
uniform float fur_sway;
uniform float squash;

void shape_chest(inout vec3 point) {
	// Anchor the lower pole while the belly settles after a jump.
	point.y -= squash * (point.y + 1.0);
	point.xz *= 1.0 + 0.55 * squash;
}
uniform bool cheek_fur = false;

void shape_cheeks(inout vec3 point) {
	float cheek = 1.0 - smoothstep(0.08, 0.47, abs(point.y + 0.23));
	float side = smoothstep(0.62, 0.95, abs(point.x));
	// Keep the eye sockets fixed while narrowing the crown and rounding the jaw.
	float crown = smoothstep(0.32, 0.92, point.y);
	point.x *= 1.0 + 0.037 * side * cheek - 0.038 * crown - 0.052 * smoothstep(0.46, 0.96, -point.y);
	float chin = smoothstep(0.45, 0.98, -point.y);
	point.y += 0.054 * expression.x * cheek * side + chin * (0.07 * expression.z - 0.038 * expression.y);
	point.x *= 1.0 + 0.028 * expression.z * chin;
	point.y += fur_sway * point.x * side * cheek;
	// Two swept locks of unequal length, attached to the lower cheek.
	float height = point.y + 0.018 * point.x - fur_sway * point.x * 0.5;
	float upper = smoothstep(-0.22, -0.15, height) * (1.0 - smoothstep(-0.15, 0.06, height));
	float lower = smoothstep(-0.46, -0.36, height) * (1.0 - smoothstep(-0.36, -0.17, height));
	float locks = side * (upper + 0.77 * lower);
	point.x *= 1.0 + 0.017 * side * cheek + 0.089 * locks;
	point.y += locks * (0.032 + 0.023 * expression.x - 0.024 * expression.z);
}
