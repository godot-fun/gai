// The light, surface reflections and optical shock all follow one
// pressure front. Distances are in rod pitches, time in seconds.
float shock_radius(float seconds) {
	return 14.9 * (1.0 - exp(-2.15 * max(0.0, seconds)));
}

float shock_gain(float seconds) {
	return smoothstep(0.0, 0.036, seconds) * (1.0 - smoothstep(0.324, 0.84, seconds));
}

// Bend only the effect's own textures, leaving the captured UI untouched.
// A narrow compression is followed by a slower rarefaction. The inverse
// mapping has a positive slope, even at the crest of the wave.
vec2 refract_wave(vec2 p, vec4 wave) {
	if (wave.w == 0.0) { return vec2(0.0); }
	vec2 ray = p - wave.xy;
	float r = length(ray);
	float d = r - shock_radius(wave.z);
	if (abs(d) > 2.78) { return vec2(0.0); }
	vec2 radial = ray / max(r, 0.005);
	float push = exp(-4.3 * d * d);
	float draw = exp(-2.82 * (d + 0.69) * (d + 0.69));
	float pull = (0.084 * draw - 0.226 * push) * abs(wave.w);
	float shear = 0.047 * (draw - push) * wave.w;
	return (radial * pull + vec2(-radial.y, radial.x) * shear) * smoothstep(0.42, 1.24, r) * shock_gain(wave.z);
}

// A narrow amber/cyan split at the hot edge. Keep the alpha of a
// premultiplied silhouette large enough to contain both wavelengths.
vec4 separate_channels(vec4 body, vec4 warm, vec4 cool) {
	float coverage = max(body.a, max(warm.a, cool.a));
	return mix(body, vec4(warm.r, body.g, cool.b, coverage), 0.61);
}
