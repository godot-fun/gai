shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/stellar_field/sf_common.gdshaderinc"

// Only the isolated field is deflected. The page supplies an unwarped contrast mask;
// its glyphs, borders and buttons never enter the bloom chain.
uniform sampler2D field_texture : filter_linear, repeat_disable;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float time = 0.0;
uniform float roll = 0.0;
uniform float inclination = 0.24;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform float finale = 0.0;
uniform vec2 pointer = vec2(0.5);
uniform float pointer_strength = 0.0;
uniform float exposure = 1.0;
uniform float fade = 1.0;
uniform bool ink = false;

float sf_contrast(vec2 uv, float level) {
	vec3 rgb = textureLod(screen_texture, uv, level).rgb;
	float luma = dot(rgb, vec3(0.26, 0.63, 0.11));
	return ink ? 1.0 - luma : luma;
}

// The inner image of the near rim sweeps across the lower part of the shadow.
// Sample the actual orbit so both images share the same moving colour and knots.
vec4 sf_returning_arc(vec2 offset, float r, float rs) {
	vec2 direction = offset / max(r * rs, 0.0001);
	float lower = max(0.0, dot(direction, vec2(sin(roll), cos(roll))));
	float arc = r - 1.044 + (0.174 + 0.44 * inclination) * lower * lower;
	float width = max(0.0062, 0.77 / (resolution.y * rs));
	float ridge = exp(-abs(arc) / width) + 0.26 * exp(-abs(arc) * 19.0);
	float glow = 0.095 * exp(-abs(arc + 0.048) * 21.0);
	float beam = 0.80 - 0.45 * dot(direction, vec2(cos(roll), -sin(roll)));
	float x = 1.04 + 0.05 * lower + 3.7 * abs(arc);
	vec2 sample_uv = hole_center + direction * rs * x * vec2(resolution.y / resolution.x, 1.0);
	return texture(field_texture, sample_uv) * (ridge + glow) * lower * beam;
}

// The near face passes in front of the silhouette. The inner edge and successive
// sheared rings sample one rotating flow, with a brighter approaching limb.
vec4 sf_foreground(vec2 p, float pixel) {
	float depth = p.y - 0.054 * exp(-p.x * p.x);
	vec2 disk = vec2(p.x, depth / (0.082 + 0.64 * inclination));
	float orbit = length(disk);
	if (depth < 0.0 || orbit < 1.10 || orbit > 5.6) {
		return vec4(0.0);
	}
	vec2 dir = disk / orbit;
	vec2 advect = sf_rotate(dir, 0.68 * orbit - time * 1.36 / sqrt(orbit));
	float wave = sf_fbm(advect * 3.4 + vec2(orbit * 6.25, time * 0.29));
	float stripe = sf_noise(advect * 7.8 + orbit * 27.0 + wave * 1.7);
	float warped = orbit + 0.083 * (wave - 0.5);
	float band = smoothstep(0.20, 0.81, 0.72 * wave + 0.28 * stripe);
	float rim = sf_gauss((warped - 1.57) / max(0.055, pixel * 4.0));
	float veil = smoothstep(1.23, 1.69, warped) * exp(-0.94 * abs(warped - 1.76));
	float beam = 0.78 - 0.61 * dir.x;
	float scatter = sf_gauss((orbit - 1.77) * 1.76);
	float light = (0.59 * rim + (0.48 + 1.04 * band) * veil + 0.094 * scatter) * beam;
	light *= (1.0 - smoothstep(0.86, 1.54, length(p))) * smoothstep(0.019, 0.11, depth);
	float heat = clamp(0.42 * rim + 0.31 * band + 0.28 * veil - 0.14 * dir.x, 0.0, 1.0);
	vec3 glow = mix(vec3(0.82, 0.16, 0.069), vec3(1.0, 0.86, 0.56), heat);
	vec3 pigment = mix(vec3(0.73, 0.23, 0.15), vec3(0.09, 0.14, 0.38), heat);
	return vec4(ink ? pigment : glow, 1.0) * min(light, 0.98);
}

void fragment() {
	vec2 aspect = vec2(resolution.x / resolution.y, 1.0);
	vec2 offset = (UV - hole_center) * aspect;
	float rs = max(hole_radius, 1.0 / resolution.y);
	float r = length(offset) / rs;
	float shadow = (1.0 - smoothstep(0.95, 1.0, r)) * smoothstep(0.01, 0.74, hole_strength) * (1.0 - smoothstep(0.84, 1.0, finale));
	float bend = smoothstep(1.15, 1.98, r) * (1.0 - smoothstep(2.0, 3.8, r));
	vec2 shift = offset * (0.52 * hole_strength * bend / max(r * r, 1.0));

	vec2 d = (UV - pointer) * aspect;
	float lens = 0.095 * min(1.0, aspect.x);
	shift += d * (0.26 * pointer_strength * exp(-dot(d, d) / (lens * lens)));
	// A narrow compression wave refracts the star field on both sides of the crest.
	float pressure = 0.0;
	if (shock_strength > 0.001) {
		float layer = (length(offset) / max(shock_radius, 0.001) - 0.97) * 11.0;
		pressure = shock_strength * exp(-layer * layer);
		shift += offset * (0.061 * layer * pressure);
	}
	vec2 source = UV + shift / aspect;
	vec4 field = texture(field_texture, source);
	if (!ink && pressure > 0.025) {
		vec2 split = offset / aspect * (0.0034 * pressure);
		field.r = texture(field_texture, source + split).r;
		field.b = texture(field_texture, source - split).b;
	}
	vec4 arc = vec4(0.0);
	if (shadow > 0.001 && r > 0.64) {
		arc = sf_returning_arc(offset, r, rs);
		if (!ink) {
			// Light scattered by the aperture just inside the photon ring.
			float side = dot(offset / (r * rs), vec2(cos(roll), -sin(roll)));
			arc.rgb += vec3(1.0, 0.49, 0.31) * (0.15 - 0.089 * side) * exp((r - 1.0) * 24.0);
		}
	}

	vec4 plasma = vec4(0.0);
	if (hole_strength > 0.001 && r < 1.54) {
		plasma = sf_foreground(sf_rotate(offset / rs, roll), 1.0 / (resolution.y * rs)) * hole_strength;
	}

	// A coarse luminance footprint protects the spaces between strokes as well as
	// the letters themselves. A uniform card background contributes no edge.
	float pixel = sf_contrast(SCREEN_UV, 0.0);
	float nearby = sf_contrast(SCREEN_UV, 2.1);
	float area = sf_contrast(SCREEN_UV, 3.6);
	float block = sf_contrast(SCREEN_UV, 4.8);
	float detail = max(abs(nearby - pixel), abs(area - pixel));
	float mask = 1.0 - smoothstep(0.15, 0.36, pixel);
	mask *= 1.0 - 0.79 * smoothstep(0.004, 0.13, detail);
	mask *= 1.0 - 0.63 * smoothstep(0.005, 0.090, block - pixel);
	float alpha = clamp(mask, 0.0, 1.0) * fade;
	if (ink) {
		// Ink is already premultiplied by the offscreen mix passes.
		float coverage = min(field.a * (1.50 - 0.50 * field.a) * exposure, 0.95);
		vec3 pigment = field.rgb / max(field.a, 0.004);
		vec4 paint = vec4(pigment * coverage, coverage);
		// Reserve the paper inside the orbit. The indigo keyline survives even
		// when a paragraph runs through the centre of the black hole.
		float rim = smoothstep(0.78, 1.0, r);
		vec4 eclipse = vec4(0.026, 0.08, 0.26, 1.0) * (0.055 + 0.75 * rim * rim);
		vec4 image = mix(paint, eclipse * (1.0 - arc.a) + arc, shadow);
		COLOR = (image * (1.0 - plasma.a) + plasma) * alpha;
	} else {
		vec3 lit = field.rgb * exposure;
		float peak = max(lit.r, max(lit.g, lit.b));
		lit *= 1.58 / (1.0 + 0.71 * peak);
		// Premultiplied emission with zero coverage adds light in the clear sky.
		COLOR = vec4(mix(lit, arc.rgb, shadow) + plasma.rgb, shadow * 0.96) * alpha;
	}
}
