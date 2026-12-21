// The same breeze reaches each surface a little later. The leading edge is
// shorter than the tail, and the entire pass recedes while browsing the list.
uniform float wind_seconds = -1.0;
uniform float edge_light_opacity : hint_range(0.0, 1.0) = 1.0;

float wind_at(float delay) {
	float t = wind_seconds - delay;
	return edge_light_opacity * smoothstep(0.0, 0.76, t) * (1.0 - smoothstep(0.76, 2.0, t));
}

// Measure the descent from the start of the list to the far shore.
// Both the soft light and the thin folds use this same moving front.
float wind_progress(float y, float height, float scale) {
	return clamp(y / max(1.0, height - 0.18 * scale), 0.0, 1.0);
}

// Keep the light subdued near the first titles and restore it toward the lake.
float upper_list_weight(float progress) {
	return 1.0 - smoothstep(0.18, 0.82, progress);
}

float descending_wind(float progress) {
	return wind_at(1.53 + 2.15 * progress);
}
