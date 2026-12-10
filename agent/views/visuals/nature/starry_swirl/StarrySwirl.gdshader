shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of the source sketch's double domain-warped FBM and four explicit swirls.
uniform float elapsed = 0.0;
uniform float response_energy = 0.0;
uniform float reasoning_energy = 0.0;
uniform float tool_pulse = 0.0;
uniform float success_pulse = 0.0;
uniform float failure_pulse = 0.0;
uniform float aspect_ratio = 1.0;
// Dark swirl regions stay translucent so the transcript remains readable underneath.
uniform float dark_alpha : hint_range(0.0, 1.0) = 0.12;
uniform float bright_alpha : hint_range(0.0, 1.0) = 0.62;
uniform float dark_level : hint_range(0.0, 1.0) = 0.10;
uniform float bright_level : hint_range(0.0, 1.0) = 0.42;

float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.0; a *= 0.5; } return v; }
float domain_warp(vec2 p, float t, out vec2 q, out vec2 r) {
	q = vec2(fbm(p + t * 0.04), fbm(p + vec2(5.2, 1.3) + t * 0.03));
	r = vec2(fbm(p + 4.0 * q + vec2(1.7, 9.2) + t * 0.025), fbm(p + 4.0 * q + vec2(8.3, 2.8) + t * 0.02));
	return fbm(p + 3.0 * r);
}
vec2 swirl(vec2 uv, vec2 c, float strength, float falloff, float direction, float t) {
	vec2 d = uv - c; float angle = direction * strength * exp(-length(d) * falloff) + t * direction * 0.018;
	return c + mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * d;
}
float stars(vec2 uv, float t) {
	float value = 0.0;
	for (int i = 0; i < 3; i++) {
		float scale = 60.0 + float(i) * 50.0; vec2 cell = floor(uv * scale); vec2 local = fract(uv * scale) - 0.5; float h = hash21(cell + float(i) * 100.0);
		if (h > 0.82) { vec2 offset = vec2(hash21(cell + 0.1), hash21(cell + 0.2)) - 0.5; float d = length(local - offset * 0.5); value += smoothstep(0.06, 0.0, d) * (0.4 + 0.6 * (sin(t * (1.5 + h * 3.0) + h * 6.28) * 0.5 + 0.5)); }
	}
	return value;
}
vec3 feature_stars(vec2 uv, float t) {
	vec3 glow = vec3(0.0);
	vec2 positions[5];
	positions[0] = vec2(0.15, 0.85); positions[1] = vec2(0.40, 0.72); positions[2] = vec2(0.62, 0.90);
	positions[3] = vec2(0.25, 0.45); positions[4] = vec2(0.88, 0.55);
	for (int i = 0; i < 5; i++) {
		float d = length(uv - positions[i]);
		float twinkle = sin(t * (1.2 + float(i) * 0.5) + float(i) * 2.1) * 0.3 + 0.7;
		glow += vec3(1.0, 1.0, 0.95) * smoothstep(0.012, 0.0, d) * twinkle;
		glow += vec3(1.0, 0.92, 0.55) * exp(-d * d * 1000.0) * twinkle * 0.8;
		glow += vec3(0.8, 0.75, 0.5) * exp(-d * d * 250.0) * twinkle * 0.3;
	}
	return glow;
}

void fragment() {
	vec2 base_uv = vec2(UV.x, 1.0 - UV.y); float t = elapsed;
	vec2 art_uv = (base_uv - 0.5) * vec2(aspect_ratio, 1.0) + 0.5;
	vec2 swirled_uv = swirl(art_uv, vec2(0.45, 0.50), 1.8, 2.0, 1.0, t);
	swirled_uv = swirl(swirled_uv, vec2(0.20, 0.75), 1.3, 3.5, -1.0, t);
	swirled_uv = swirl(swirled_uv, vec2(0.78, 0.35), 1.0, 4.0, -1.0, t);
	swirled_uv = swirl(swirled_uv, vec2(0.30, 0.25), 0.8, 5.0, 1.0, t);
	vec2 p = swirled_uv * 2.5; vec2 q, r; float f = domain_warp(p, t, q, r);
	vec3 col = vec3(0.03, 0.04, 0.16);
	col = mix(col, vec3(0.08, 0.16, 0.40), smoothstep(0.45, 0.55, f));
	col = mix(col, vec3(0.24, 0.38, 0.65), smoothstep(0.55, 0.67, f));
	col = mix(col, vec3(0.50, 0.58, 0.76), smoothstep(0.67, 0.76, f));
	col = mix(col, vec3(0.24, 0.38, 0.65), smoothstep(0.76, 0.88, f));
	col = mix(col, vec3(0.06, 0.20, 0.38), smoothstep(0.3, 0.6, length(r)) * smoothstep(0.5, 0.35, f) * 0.45);
	col = mix(col, vec3(0.012, 0.008, 0.055), smoothstep(0.38, 0.12, f) * 0.92);
	vec2 qx, rx, qy, ry; float fx = domain_warp(p + vec2(0.005, 0.0), t, qx, rx); float fy = domain_warp(p + vec2(0.0, 0.005), t, qy, ry);
	float edge = length(vec2(fx - f, fy - f)) / 0.005;
	float edge_glow = smoothstep(0.85, 2.6, edge);
	float edge_line = smoothstep(0.55, 1.05, edge) * (1.0 - smoothstep(1.05, 1.75, edge));
	// A narrow pale-blue stroke gives the warped field the crisp painted contour visible in the source.
	col = mix(col, vec3(0.62, 0.72, 0.96), edge_line * 0.62);
	col = mix(col, vec3(0.36, 0.52, 0.82), edge_glow * 0.22);
	col += vec3(0.42, 0.56, 0.86) * pow(edge_glow, 2.6) * 0.18;
	col += vec3(0.25, 0.18, 0.05) * smoothstep(0.72, 0.82, f) * 0.4;
	float darkness = 1.0 - smoothstep(0.4, 0.65, f); float star = stars(art_uv, t) * darkness;
	col += vec3(1.0, 1.0, 0.95) * star * 1.8 + vec3(0.95, 0.88, 0.55) * pow(max(star, 0.0), 0.5) * 0.3;
	col += feature_stars(art_uv, t) * darkness;
	vec2 moon = art_uv - vec2(0.74, 0.76); float md = length(moon); float disc = smoothstep(0.06, 0.056, md);
	float craters = fbm(art_uv * 40.0) * 0.12; col = mix(col, vec3(0.98, 0.95, 0.80) - craters, disc);
	col += vec3(0.55, 0.55, 0.45) * exp(-md * md * 50.0) * 0.3;
	col += vec3(0.95, 0.92, 0.75) * exp(-md * md * 180.0) * 0.6;
	col *= 1.0 - dot(base_uv - 0.5, base_uv - 0.5) * 0.35; col = pow(max(col, vec3(0.0)), vec3(0.95));
	// Keep bright stars and contours present while letting dark swirls reveal the transcript below.
	float brightness = max(max(col.r, col.g), col.b);
	float scene_alpha = mix(dark_alpha, bright_alpha, smoothstep(dark_level, bright_level, brightness));
	COLOR = vec4(col, scene_alpha);
}
