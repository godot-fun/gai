// Colors are evaluated in the vertex stage. The same folded leaf can carry a
// vernal flower or a palmate autumn blade before it becomes a feather.
vec3 plum(float t) {
	vec3 dark = night ? vec3(0.24, 0.035, 0.15) : vec3(0.24, 0.023, 0.10);
	vec3 heart = night ? vec3(0.99, 0.32, 0.46) : vec3(0.81, 0.12, 0.25);
	vec3 veil = night ? vec3(1.00, 0.89, 0.79) : vec3(1.00, 0.69, 0.65);
	return mix(mix(dark, heart, smoothstep(0.11, 0.64, t)), veil, smoothstep(0.54, 1.04, t));
}

vec3 maple(float t) {
	vec3 claret = night ? vec3(0.25, 0.018, 0.095) : vec3(0.29, 0.03, 0.09);
	vec3 flame = night ? vec3(0.97, 0.16, 0.044) : vec3(0.77, 0.09, 0.024);
	vec3 sun = night ? vec3(1.0, 0.69, 0.12) : vec3(0.94, 0.46, 0.04);
	return mix(mix(claret, flame, smoothstep(0.12, 0.61, t)), sun, smoothstep(0.52, 0.98, t));
}

vec3 frost(float t) {
	vec3 dusk = night ? vec3(0.045, 0.088, 0.28) : vec3(0.056, 0.102, 0.21);
	vec3 lapis = night ? vec3(0.25, 0.61, 0.92) : vec3(0.17, 0.35, 0.61);
	vec3 snow = night ? vec3(0.90, 0.99, 1.0) : vec3(0.64, 0.86, 0.96);
	return mix(mix(dusk, lapis, smoothstep(0.0, 0.60, t)), snow, smoothstep(0.44, 0.96, t));
}

// Fold the plane into five sectors. Each petal has a split tip, a slender
// central crease and a pale rim. The stamens remain legible on larger blooms.
vec4 plum_blossom(vec2 p, vec3 base, float variation) {
	float d = length(p);
	float a = atan(p.y, p.x + 0.0001);
	float phase = a * 5.0 + 0.34 * sin(2.0 * a + variation);
	float lobe = 0.5 + 0.5 * cos(phase);
	float radius = 0.39 + 0.51 * pow(lobe, 0.39) - 0.128 * pow(lobe, 18.0);
	radius *= 0.95 + 0.052 * cos(a * 3.0 + variation * 4.0);
	float aa = clamp(0.61 * fwidth(d), 0.018, 0.21);
	float edge = smoothstep(radius - 0.18, radius, d);
	float crease = 0.15 * pow(lobe, 4.2) + 0.06 * sin(phase);
	vec3 ink = mix(base, plum(0.25), 0.41 * (1.0 - smoothstep(0.05, 0.47, d)) + crease);
	vec3 silk = night ? vec3(1.0, 0.88, 0.80) : vec3(1.0, 0.77, 0.70);
	ink = mix(ink, silk, 0.50 * edge + 0.15 * smoothstep(0.17, 0.72, d));
	float thread = bell((d - 0.22) * 20.0) * pow(abs(sin(a * 5.0)), 4.0);
	ink = mix(ink, gold(0.94), min(1.0, bell(d * 7.0) + thread));
	return vec4(ink, 1.0 - smoothstep(radius - aa, radius + aa, d));
}

// Seven tapering lobes share a central vein. Short basal fingers and a fine
// petiole distinguish the silhouette of a maple from a radial star.
vec4 maple_leaf(vec2 p, vec3 base, float variation) {
	p.x += 0.17;
	float a = atan(p.y, p.x + 0.0001);
	float lobe = clamp(floor(a * 1.41 + 0.5), -3.0, 3.0);
	float fold = a - lobe * 0.71;
	float r = length(p);
	float lengthwise = r * cos(fold);
	float across = r * sin(fold);
	float reach = 1.03 - abs(lobe) * 0.11 - 0.24 * step(2.5, abs(lobe));
	reach *= 0.98 + 0.039 * sin(lobe * 4.72 + 7.0 * variation);
	float u = clamp(lengthwise / reach, 0.0, 1.0);
	float serration = 0.021 * sin(u * 44.0 + lobe) * u;
	float span = (0.21 - 0.084 * u) * pow(max(0.0, sin(u * PI)), 0.83) + serration;
	float outline = max(abs(across) - span, max(-lengthwise, lengthwise - reach));
	outline = min(outline, max(abs(p.y) - 0.019, abs(p.x + 0.31) - 0.42));
	float aa = clamp(fwidth(r) * 0.58, 0.017, 0.16);
	float vein = 1.0 - smoothstep(0.0, 0.018 + aa, abs(across));
	vec3 ink = base * (0.83 + 0.16 * smoothstep(-aa, aa, across));
	ink = mix(ink, gold(0.89), 0.26 * vein + 0.21 * u * u);
	return vec4(ink, 1.0 - smoothstep(-aa, aa, outline));
}

// The largest foreground flakes have six forked arms. Distant flakes are
// subpixel, so a soft kernel gives them a steadier exposure in motion.
float snow_crystal(vec2 p, float depth) {
	float r = length(p);
	if (depth < 0.969) {
		return bell(r * 2.5) * 1.42;
	}
	float a = atan(p.y, p.x + 0.00001);
	float f = abs(mod(a + PI / 6.0, PI / 3.0) - PI / 6.0);
	vec2 spoke = r * vec2(cos(f), sin(f));
	float gap = spoke.y;
	gap = min(gap, max(abs(spoke.y - spoke.x + 0.38) * 0.71, spoke.y - 0.155));
	gap = min(gap, max(abs(spoke.y - spoke.x + 0.65) * 0.71, spoke.y - 0.11));
	float aa = clamp(fwidth(r), 0.03, 0.27);
	float ribs = (1.0 - smoothstep(0.0, 0.026 + 0.84 * aa, gap)) * (1.0 - smoothstep(0.79, 0.95, r));
	return ribs + 0.32 * bell(r * 2.7);
}

// The paired wings of a hanging raceme curl around a pale keel.
vec4 wisteria(vec2 p, vec3 pigment) {
	vec2 v = vec2(abs(p.x), p.y);
	float wing = length((v - vec2(0.37, -0.10 - 0.32 * v.x)) * vec2(0.91, 1.18)) - 0.48;
	float keel = length((v - vec2(0.13, 0.25)) * vec2(1.45, 0.94)) - 0.49;
	float aa = clamp(fwidth(p.y) * 0.62, 0.022, 0.35);
	float silk = (0.19 + 0.44 * v.x) * smoothstep(-0.35, -0.06, wing);
	vec3 pearl = night ? vec3(0.95, 0.91, 1.0) : vec3(0.82, 0.78, 1.0);
	vec3 base = mix(pigment, pearl, silk);
	vec3 hood = mix(pigment * vec3(0.62, 0.44, 0.90), pearl, 0.36 * smoothstep(-0.02, 0.74, p.y));
	base = mix(base, hood, 1.0 - smoothstep(-aa, aa, keel));
	base = mix(base, gold(1.0), 0.92 * bell(length(p + vec2(0.0, 0.13)) * 5.0));
	return vec4(base, 1.0 - smoothstep(-aa, aa, min(wing, keel)));
}
