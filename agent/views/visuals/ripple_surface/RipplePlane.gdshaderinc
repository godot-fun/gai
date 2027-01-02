// Relative propagation speeds of the swell and the trailing ripples.
const vec2 WAVE_SPEEDS = vec2(1.0, 0.74);

// A shallow tilt makes the far end of the pool recede. Apply the same
// projection to the incident drops and the rays used to see the surface.
vec2 pool_uv(vec2 screen) {
	return vec2(0.5, 0.0) + vec2(screen.x - 0.5, screen.y * 1.35) / (1.0 + 0.35 * screen.y);
}
