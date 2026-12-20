// The plane of the ring is also used by the lens for occlusion and shadows.
// Vertical compression is the sine of the observer's elevation above the equator.
vec3 rings(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float u = uv.x;
	float v = uv.y - 0.5;
	float t = cue.y;
	float s = cue.z;
	float elevation = ring_elevation(cue);
	float phase = part * 2.399;
	float band = part / 13.0;
	float radius = 0.264 + 0.411 * band + (0.023 + 0.068 * band) * v;
	if (part > 9.5) {
		radius += 0.036;
	}
	float a = TAU * u - t * 0.57 / (0.51 + band) + phase;
	float warp = 0.014 * sin(phase + 3.0 * a + t * 0.76) + 0.022 * sin(a + t * 1.9 - 4.0 * v);
	float spread = smoothstep(0.18, 0.81, band);
	radius += warp * spread;
	vec2 orbit = radius * axis(a);
	vec3 p = vec3(orbit.x, orbit.y * elevation, orbit.y * sqrt(1.0 - elevation * elevation));
	p.y += 0.61 * warp * spread + 0.004 * cos(9.0 * a + v * 7.1 + phase);
	vec3 sun = ring_sun(cue);
	float alignment = min(dot(p, sun), 0.0);
	float daylight = smoothstep(0.166, 0.245, length(p - sun * alignment));
	float glint = pow(0.5 + 0.5 * cos(a - phase + t * 0.94), 6.0);
	vec3 ice = mix(vec3(0.046, 0.63, 1.0), vec3(0.46, 0.18, 1.0), s);
	vec3 molten = mix(vec3(1.0, 0.33, 0.046), vec3(1.0, 0.63, 0.24), s);
	hue = mix(ice, molten, 0.52 + 0.46 * cos(8.14 * band + 1.19 * sin(a + s * TAU) + 0.5 * v));
	hue = mix(hue, vec3(0.95, 0.94, 1.0), 0.13 + 0.28 * glint);
	power = (0.091 + 0.89 * daylight) * (0.22 + 1.03 * glint + 0.24 * cos(phase + 2.5)) * (1.53 - band);
	power = max(0.057, power) * (1.0 - 0.35 * spread);
	p.xy = turn(ring_tilt(cue)) * p.xy;
	return p * orbit_scale();
}

vec3 rings_light(float part, vec2 uv, vec3 hue) {
	float y = uv.y - 0.5;
	float dist = abs(y);
	float stria = sin(TAU * (uv.y * 4.0 + 0.21 * part));
	float rocks = noise(vec2(374.0 * uv.x, 78.0 * y + part * 1.43));
	float fragments = noise(vec2(69.4 * uv.x, 13.0 * y + 1.7 * part));
	float streams = 0.93 * line(y, 0.019) + 0.49 * line(y - 0.24, 0.012);
	streams += 0.21 * line(stria, 0.142) + 0.073 * line(0.45 - dist, 0.037);
	float veil = 0.018 + 0.083 * fragments + 0.54 * rocks * rocks * fragments;
	return hue * (veil + streams) * (1.0 - smoothstep(0.21, 0.5, dist));
}
