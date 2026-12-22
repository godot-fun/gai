shader_type canvas_item;
render_mode unshaded;

// The 3D stage stores gamma-encoded highlights in an 8-bit transparent target.
// Composite the light spill locally so empty corners leave chat pixels untouched.
uniform sampler2D u_halo : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D u_highlights : filter_linear, repeat_disable, hint_default_black;
uniform float u_bloom = 0.0;
uniform bool u_smooth = true;
uniform vec2 u_center = vec2(0.5, 0.5);
uniform float u_aspect = 1.777;
uniform float u_time = 0.0;
uniform float u_flash = 0.0;
uniform float u_ca = 0.001;
uniform float u_grain = 0.028;
uniform float u_vignette : hint_range(0.0, 1.0) = 0.85;
uniform float u_shock = -1.0;
uniform float u_shock_str = 1.0;
uniform float u_exposure = 1.0;
uniform float u_fade = 1.0;
uniform float u_energy = 0.0;
uniform float u_haze = 1.0;
uniform float u_reveal = 1.0;
uniform vec3 u_accent : source_color = vec3(0.62, 0.74, 1.0);

// Must match LF_HDR_MAX in LiquidStudioEnv.gdshaderinc.
const float LF_HDR_MAX = 3.0;
// Peak opacity of the haze at the sculpture: low enough to read chat text and buttons through.
const float HAZE_CORE_ALPHA = 0.24;

vec3 aces_fit(vec3 v) {
	v *= 0.6;
	return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
}

float hash_g(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Near-black void with a soft cool core haze behind the sculpture, in linear light.
vec3 backdrop(float r_from_center) {
	vec3 col = vec3(0.004, 0.0042, 0.005);
	col += vec3(0.018, 0.021, 0.028) * exp(-r_from_center * r_from_center * 2.2) * (0.6 + u_energy * 0.5) * u_reveal;
	col += mix(vec3(0.6, 0.68, 0.85), u_accent, 0.3) * 0.03 * exp(-r_from_center * 1.4) * u_energy * u_reveal;
	col += vec3(0.8, 0.85, 1.0) * u_flash * 0.22 * exp(-r_from_center * 0.9);
	return col;
}

// Opacity of that haze: a soft core that falls off to almost nothing at the frame edges.
float backdrop_alpha(float r_from_center) {
	float core = HAZE_CORE_ALPHA * u_haze * exp(-r_from_center * r_from_center * 12.0);
	return clamp(core * u_reveal + u_flash * 0.35 * exp(-r_from_center * 0.9), 0.0, 1.0);
}

// Work on premultiplied samples. Smooth along a high-contrast edge and
// limit the cross-edge contribution to isolated highlights and dark holes.
float luma(vec4 c) {
	return dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
}

// Fragment COLOR already contains the texture alpha, which would mask the halo.
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec2 uv = UV;
	vec2 d = uv - u_center;
	d.x *= u_aspect;
	float r = length(d);
	vec2 dir = d / max(r, 1e-4);
	dir.x /= u_aspect;
	vec2 suv = uv;
	if (u_shock >= 0.0) {
		float rad = 0.05 + u_shock * 1.35;
		float delta = (r - rad) * 13.0;
		float ring = exp(-delta * delta) * (1.0 - u_shock);
		suv -= dir * ring * 0.04 * u_shock_str;
	}

	vec4 scene = texture(TEXTURE, suv);
	if (u_smooth && (scene.a > 0.005 || r < 0.5)) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec4 north = texture(TEXTURE, suv - vec2(0.0, px.y));
		vec4 south = texture(TEXTURE, suv + vec2(0.0, px.y));
		vec4 east = texture(TEXTURE, suv + vec2(px.x, 0.0));
		vec4 west = texture(TEXTURE, suv - vec2(px.x, 0.0));
		vec4 y = vec4(luma(north), luma(south), luma(east), luma(west));
		float center = luma(scene);
		float low = min(min(y.x, y.y), min(y.z, y.w));
		float high = max(max(y.x, y.y), max(y.z, y.w));
		float contrast = max(high, center) - min(low, center);
		if (contrast >= 0.045) {
			vec2 tangent = vec2(y.x - y.y, y.z - y.w);
			vec2 offset = px * tangent * (0.69 / max(0.028, length(tangent)));
			vec4 aa = (texture(TEXTURE, suv + offset) + texture(TEXTURE, suv - offset)) * 0.5;
			vec4 around = (north + south + east + west) * 0.25;
			float peak = abs(center - luma(around)) / contrast;
			float amount = smoothstep(0.045, 0.34, contrast);
			float weight = smoothstep(0.13, 0.72, peak);
			scene = mix(scene, aa, 0.66 * amount);
			scene = mix(scene, around, weight * amount * 0.45);
		}
	}
	vec3 col = scene.rgb;
	// Dispersion belongs to the solid metal. Isolated glints and transparent
	// edges must not break into red and blue pixels as they move.
	if (scene.a > 0.8) {
		vec2 off = (suv - u_center) * u_ca;
		vec4 plus = texture(TEXTURE, suv + off);
		vec4 minus = texture(TEXTURE, suv - off);
		float solid = smoothstep(0.79, 0.995, min(plus.a, minus.a));
		col.rb = mix(col.rb, vec2(plus.r, minus.b), solid * 0.38);
	}
	float cover = scene.a;
	// Convert the premultiplied viewport back to straight color before grading.
	col /= max(cover, 0.034);
	col = pow(max(col, vec3(0.0)), vec3(2.2)) * LF_HDR_MAX;

	// The haze sits behind the sculpture but over the chat, so it is added on top of the body and
	// its own opacity only counts where the scene does not already cover the pixel.
	r /= min(u_aspect, 1.0);
	vec3 spill = vec3(0.0);
	if (u_bloom > 0.0) {
		// Combine short-range halation, a wider glow and a faint outer scatter.
		vec2 step_uv = 1.0 / vec2(textureSize(u_highlights, 0));
		vec2 a = step_uv * vec2(0.67, 0.67);
		vec2 b = vec2(a.x, -a.y);
		vec3 close = (texture(u_highlights, suv + a).rgb + texture(u_highlights, suv - a).rgb
			+ texture(u_highlights, suv + b).rgb + texture(u_highlights, suv - b).rgb) * 0.25;
		vec3 mid = texture(u_halo, suv).rgb;
		vec3 far_glow = (texture(u_halo, suv + a * 7.5).rgb + texture(u_halo, suv - a * 7.5).rgb
			+ texture(u_halo, suv + b * 7.5).rgb + texture(u_halo, suv - b * 7.5).rgb) * 0.25;
		spill = (close * 0.48 + mid * 0.83 + far_glow * 0.32) * u_bloom;
	}
	float light = max(spill.r, max(spill.g, spill.b));
	float halo = 1.0 - exp(-light * 2.8);
	vec3 tint = spill / max(light, 0.01);
	vec3 haze = backdrop(r) + tint * halo * 0.95;
	float surface = cover;
	cover += halo * (1.0 - cover);
	float coverage = cover + backdrop_alpha(r) * (1.0 - cover);
	col = mix(haze, col + spill * 0.105, surface / max(coverage, 0.0001));

	col *= u_exposure * (1.0 + u_flash * 1.4);
	col = aces_fit(col);

	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(col, col * vec3(0.93, 0.98, 1.07), (1.0 - l) * 0.55);
	col = mix(vec3(l), col, 0.94);

	col *= 1.0 - smoothstep(0.35, 1.0, r) * u_vignette;
	col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));

	// grain in perceptual space, after the encode
	float alpha = clamp(coverage, 0.0, 1.0) * u_fade * opacity;
	// Grain only where the overlay actually paints, so the chat underneath never looks dirty.
	float g = hash_g(uv * vec2(1931.0, 1173.0) + fract(u_time * 7.31) * 113.0) - 0.5;
	col += g * u_grain * (0.35 + (1.0 - l) * 0.65) * alpha;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), alpha);
}
