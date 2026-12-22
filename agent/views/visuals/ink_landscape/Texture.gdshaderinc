// Texture follows the local value of the original pigment. Keep unpainted
// reserves intact. A painterly stroke is anchored to the sheet, independent
// of the screen resolution and of the time spent watching a painting.
float texture_stroke(vec2 q, float tone, float texture_scale) {
	vec2 p = q * vec2(1.0, 0.97);
	float scatter = noise(p * 0.057) - 0.5;
	float darkness = 0.0;
	if (season == SUMMER || season == SHU || season == TEMPLE) {
		// Axe cuts. Sloping faces alternate sharp fins and broad pale facets.
		float cut = p.x + 0.58 * p.y + 4.8 * scatter;
		float facet = noise(vec2(cut * 0.16, p.y * 0.028));
		float lip = 1.0 - smoothstep(0.012, 0.109, abs(facet - 0.47));
		darkness = 0.261 * lip + 0.119 * scatter - 0.074;
	} else if (season == JADE || season == ISLE) {
		// Folded bands of stone under the mineral glaze.
		float ridge = p.y + 0.233 * p.x + 3.47 * floor(noise(p * 0.021) * 3.7);
		float fold = noise(vec2(p.x * 0.024, ridge * 0.161));
		darkness = 0.27 * (smoothstep(0.39, 0.89, fold) - 0.29) + 0.083 * scatter;
	} else if (season == WINTER || season == DESERT || season == HOME) {
		// A nearly dry tip scratches only along the broken edge.
		float hair = noise(vec2(0.027 * p.x, 0.83 * (p.y - 0.316 * p.x)));
		darkness = 0.24 * scatter + 0.17 * (hair - 0.517);
	} else if (season == SPRING || season == HARBOR || season == STUDY) {
		// Wet, overlapping, horizontally loaded Mi dots in the haze.
		vec2 dabs = p * vec2(0.091, 0.213) + vec2(4.32 * scatter, 0.937 * scatter);
		float dab = smoothstep(0.623, 0.839, noise(dabs));
		darkness = 0.23 * (dab - 0.129) + 0.106 * scatter;
	} else {
		// Fine trailing hemp fibres, following the slope one beside another.
		float axis = p.x + 0.219 * p.y + 11.8 * sin(p.y * 0.016) + 4.16 * scatter;
		float drag = noise(vec2(axis * 0.34, p.y * 0.032));
		darkness = 0.252 * (drag - 0.51) + 0.096 * scatter;
	}
	return darkness * smoothstep(0.018, 0.28, tone) * (1.0 - smoothstep(0.47, 0.94, tone)) * texture_scale;
}

// Capillary spread runs faster along the paper fibres. Two seep lobes
// meet at a tide line, with the darkest pigment left where the pool dries.
vec2 wick_load(sampler2D plate, vec2 uv, float lod, float age, float ink) {
	vec2 paper = vec2(textureSize(plate, 0));
	vec2 q = uv * paper;
	float moisture = 1.0 - smoothstep(-0.203, 0.561, age);
	float channel = noise(q * vec2(0.083, 0.312)) - 0.5;
	float stain = wash_noise(q * 0.031 + vec2(36.7, 8.1)) - 0.5;
	vec2 fibres = vec2(12.7, 5.7) * (channel + stain * 0.89) / paper;
	float feather = load_ink(plate, uv + fibres, lod + 2.46);
	float spread_out = load_ink(plate, uv - fibres * 0.57, lod + 3.79);
	float pool = smoothstep(0.0, 0.26, max(ink, spread_out));
	float d = age + (channel * 0.137 + stain * 0.24) * moisture;
	float edge = 1.0 - smoothstep(0.0, 0.138, abs(d - 0.031));
	float fleck = smoothstep(0.413, 0.597, feather + 0.44 * stain + 0.34 * channel);
	float pigment = mix(spread_out, feather, 0.54 + 0.41 * channel);
	float seed = 0.48 * edge * (pigment + 0.18 * fleck);
	float filaments = 0.194 * channel * moisture * pool;
	return vec2(seed + filaments, d);
}
