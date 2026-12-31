// All looks derive their tones from the current frame. Texture coordinates are
// anchored to the display so a stationary UI never acquires drifting decoration.
vec3 print_filter(vec2 uv, vec2 size, vec3 source) {
	vec2 pixel = uv * size;
	vec2 texel = 1.0 / size;
	float light = step(0.5, luminance(paper.rgb));
	float polarity = 1.0 - 2.0 * light;
	float value = luminance(source);
	float signal = mix(value, 1.0 - value, light);
	vec3 base = mix(ink_color.rgb, paper_color.rgb, light);
	vec3 accent = tint_color.rgb;
	vec3 soft = textureLod(ui, uv, 2.0).rgb;
	vec3 wide = textureLod(ui, uv, 4.5).rgb;
	float detail = polarity * (value - luminance(soft));
	float halo = max(0.0, polarity * (luminance(wide) - value));
	float density = clamp(signal * 1.46 + detail * 0.28, 0.0, 1.0);
	vec3 grade = mix(base, accent, density);
	vec3 chroma = source - value;

	if (mode == 88) {
		// Split-tone film stock with soft shoulders and highlight diffusion.
		float mid = smoothstep(0.035, 0.84, signal);
		grade = mix(base, accent, 0.055 + 0.69 * mid);
		grade += 0.64 * chroma + polarity * vec3(0.36 * signal + detail * 0.25);
		grade = mix(grade, accent, min(0.36, halo * 1.45));
	} else if (mode == 89) {
		// Raking light follows the screen's own contours, including panel bevels.
		vec2 offset = vec2(1.0, 1.0) * texel;
		float slope = luminance(textureLod(ui, uv - offset, 0.8).rgb - textureLod(ui, uv + offset, 0.8).rgb);
		float bevel = clamp(slope * 1.8, -0.38, 0.38);
		grade += bevel * mix(vec3(1.0), accent, 0.32) + 0.26 * chroma;
		grade += 0.025 * sin(pixel.y * 2.094 + pixel.x * 0.27);
	} else if (mode == 90) {
		// Phosphor triads and bloom are driven by the energy of the actual pixels.
		vec3 triad = cos(pixel.x * 2.094395 + vec3(0.0, 2.094395, 4.18879));
		float scan = cos((pixel.y - 0.5) * 3.14159265);
		grade = mix(base, accent, clamp(0.085 + density + halo * 1.5, 0.0, 1.0));
		grade += polarity * (triad * 0.016 + 0.023 * scan) + chroma * 0.29;
	} else if (mode == 91) {
		// Spectral dispersion separates the edges in the source; flat areas stay flat.
		vec2 shift = texel * vec2(1.65 + activity * 0.6, 0.45);
		vec3 split = vec3(textureLod(ui, uv + shift, 0.0).r, source.g, textureLod(ui, uv - shift, 0.0).b);
		grade += 0.27 * (split - source) + 0.6 * chroma;
		grade += polarity * halo * mix(accent, vec3(1.0), 0.32);
	} else if (mode == 92) {
		// Two registered, rotated halftone screens. Dot area follows local exposure.
		vec2 grid = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * pixel / 5.5;
		float a = length(fract(grid) - 0.5);
		float b = length(fract(grid.yx * vec2(-1.0, 1.0) + 0.5) - 0.5);
		float radius = 0.105 + 0.43 * sqrt(clamp(signal, 0.0, 1.0));
		float dots = 1.0 - smoothstep(radius - 0.09, radius + 0.09, a);
		float ink = 1.0 - smoothstep(radius - 0.1, radius + 0.1, b);
		grade = mix(base, accent, 0.55 * density + dots * 0.23);
		grade += polarity * vec3(0.055, 0.085, 0.105) * ink + chroma * 0.36;
	} else {
		// Foil changes hue across the entire sheet as the virtual light tilts.
		float tilt = 0.53 + 0.19 * sin(TIME * 0.34);
		float angle = dot(uv - 0.5, vec2(tilt, 1.0 - tilt)) + 0.41 * luminance(soft);
		vec3 iridescence = 0.5 + 0.5 * cos(8.5 * angle + vec3(0.0, 2.094, 4.189) + TIME * 0.19);
		grade = mix(grade, iridescence, 0.19 + 0.11 * density);
		grade += 0.47 * chroma + polarity * (0.27 * detail + 0.018 * cos((pixel.x + pixel.y) * 2.1));
	}
	return grade;
}
