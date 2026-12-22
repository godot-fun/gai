shader_type sky;

// Three broad softboxes, evaluated only when the static reflection map is baked.
// Wrap longitude so the left and right edges of the image meet seamlessly.
float panel(vec2 uv, vec2 center, vec2 size) {
	vec2 d = abs(uv - center);
	d.x = min(d.x, 1.0 - d.x);
	d /= size;
	d *= d;
	return 0.34 * exp(-2.1 * dot(d, d));
}

void sky() {
	float latitude = (SKY_COORDS.y - 0.48) / 0.38;
	float light = 0.014 + 0.018 * exp(-latitude * latitude);
	light += panel(SKY_COORDS, vec2(0.14, 0.30), vec2(0.18, 0.24));
	light += panel(SKY_COORDS, vec2(0.52, 0.18), vec2(0.22, 0.13));
	light += panel(SKY_COORDS, vec2(0.84, 0.42), vec2(0.13, 0.28));
	COLOR = vec3(1.005, 1.0, 0.995) * light;
}
