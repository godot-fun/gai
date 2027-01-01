shader_type canvas_item;
render_mode unshaded;

#include "../VisualBlend.gdshaderinc"
#include "Light.gdshaderinc"

uniform sampler2D gallery : repeat_disable, filter_linear;
uniform sampler2D letter : repeat_disable, filter_linear;
uniform vec4 lens; // eye coordinates, focal length, aspect
uniform float pool_width;
uniform vec2 last_arch; // spring height and distance to the far arch
uniform vec3 boat; // position on the water and heading
uniform vec3 splash; // water coordinates and age
uniform float distance_along;

#include "Horizon.gdshaderinc"

vec3 fold_over(vec3 scene, vec2 local, float center) {
	vec2 plane = local / paper_radius();
	if (max(abs(plane.x), abs(plane.y)) >= 1.0) {
		return scene;
	}
	vec2 tex = vec2(0.5, center) + plane * vec2(0.5, -0.25);
	vec4 sheet = textureLod(letter, tex, 0.0);
	return sheet.rgb + scene * (1.0 - sheet.a);
}

// Water runs past the viewer even as the camera wraps by one arch.
// Both longitudinal frequencies complete whole cycles over 100 metres.
vec2 water_normal(vec2 floor_pos, float slope) {
	vec2 phase = fract(distance_along * vec2(0.48, 1.90));
	float mip = clamp(log2(floor_pos.y * 0.115), 0.0, 3.0);
	vec2 uv_a = floor_pos * vec2(0.14, 0.48) + vec2(0.0, phase.x) + vec2(0.012, -0.11) * clock;
	vec2 uv_b = floor_pos * vec2(0.37, 1.90) + vec2(0.0, phase.y) + vec2(-0.015, 0.088) * clock;
	float a = textureLod(grain, uv_a, mip).r;
	float b = textureLod(grain, uv_b, mip + 0.65).r;
	vec2 sweep = vec2(floor_pos.x * 0.34, slope * 4.5 + a * 0.074);
	float c = textureLod(grain, sweep + vec2(0.0, clock * 0.13), 0.12).r;
	return vec2(b - 0.5, (a - 0.5) * 0.85 + (b - 0.5) * 0.52 + (c - 0.5) * 0.82);
}

float circle_wave(vec2 floor_pos) {
	float t = splash.z;
	float d = length(floor_pos - splash.xy) - 5.4 * t;
	float amplitude = smoothstep(0.0, 0.038, t) * (1.0 - smoothstep(0.12, 1.0, t));
	return sin(17.0 * d) * exp(-d*d * 3.6) * amplitude;
}

// A narrow bow wave, soft contact shadow and broken reflection share
// the three-dimensional boat's position until the sheet leaves the pool.
vec3 water_light(vec3 scene, vec2 floor_pos, float slope, float ripple, float ring, float pool) {
	vec3 tint = day ? vec3(0.13, 0.42, 0.57) : vec3(0.003, 0.059, 0.087);
	float fresnel = smoothstep(0.025, 0.67, slope);
	scene = mix(scene, tint, pool * (0.30 + 0.43 * fresnel));
	float path = exp(-abs(floor_pos.x) * 1.73) * pool;
	float glint = smoothstep(0.21, 0.48, ripple) * 0.55 + smoothstep(0.04, 0.18, ripple) * 0.14;
	scene += path * (0.12 + glint) * mix(skylight(), brass_light(), day ? 0.92 : 0.24);

	vec2 delta = floor_pos - boat.xy;
	vec2 forward = vec2(cos(boat.z), sin(boat.z));
	vec2 stern = delta - forward * clamp(dot(delta, forward), -0.42, 0.42);
	float r = length(stern);
	float crest = 0.5 + 0.5 * cos(r * 21.0 - clock * 4.7 + ripple * 2.0);
	float wake = exp(-r * 1.77) * (0.12 + pow(crest, 5.0) * 0.49 + 0.66 * glint);
	float contact = (1.0 - smoothstep(0.04, 0.23, takeoff.x)) * pool;
	scene *= 1.0 - exp(-r * 8.3) * contact * 0.66;
	scene += brass_light() * wake * contact;
	return scene + pool * (ring * 0.11 + 0.58 * max(0.0, ring)) * skylight();
}

// Protect low-contrast panel fills in addition to glyphs and icons.
float exposure(vec2 screen, float y) {
	vec4 reading = protected_ui(screen);
	float contrast = visual_peak(abs(textureLod(ui, screen, 5.1).rgb - paper.rgb));
	float ink = smoothstep(0.012, 0.081, contrast);
	float fill = visual_peak(abs(reading.rgb - paper.rgb));
	float faint = smoothstep(0.006, 0.016, fill) * (1.0 - smoothstep(0.026, 0.048, fill));
	float quiet = (1.0 - 0.56 * ink) * (1.0 - 0.38 * faint);
	float margin = 0.64 + 0.36 * smoothstep(0.012, 0.12, y);
	return (1.0 - reading.a) * quiet * margin;
}

void fragment() {
	vec2 scale = vec2(lens.w, -1.0) / lens.z;
	vec2 ray = (UV - horizon) * scale;
	float depth = lens.y / max(0.0001, -ray.y);
	vec2 floor_pos = vec2(lens.x + ray.x * depth, depth);
	float pool = (1.0 - smoothstep(pool_width - 0.035, pool_width, abs(floor_pos.x))) * smoothstep(0.0, 0.006, -ray.y);
	vec2 local = ray * boat.y + lens.xy - vec2(boat.x, takeoff.y);

	vec2 offset = vec2(0.0);
	float ripple = 0.0;
	float ring = 0.0;
	if (pool > 0.0) {
		vec2 wave = water_normal(floor_pos, -ray.y);
		if (splash.z < 1.0) {
			ring = circle_wave(floor_pos);
		}
		ripple = wave.y + 0.44 * ring;
		offset = vec2(wave.x * 0.018 / lens.w, ripple * 0.045);
		offset *= pool * smoothstep(0.0, 0.085, -ray.y);
		offset *= 0.25 + 0.75 * smoothstep(0.0, 0.31, pool_width - abs(floor_pos.x));
	}
	vec2 p = ray + offset * scale;
	vec4 building = textureLod(gallery, UV + offset, 0.0);
	if (pool > 0.0) {
		// A wider footprint in the reflection softens sub-pixel trim.
		vec2 blur = vec2(0.00042 / lens.w, 0.00182) * pool;
		building = building * 0.58 + 0.21 * (textureLod(gallery, UV + offset + blur, 0.0)
			+ textureLod(gallery, UV + offset - blur, 0.0));
	}
	float pixel = scale.x / float(textureSize(gallery, 0).x);
	vec3 scene = building.rgb;
	if (building.a < 1.0) {
		vec2 view = vec2(p.x, mix(p.y, abs(p.y), pool));
		scene += landscape(view, pixel) * (1.0 - building.a);
	}
	if (abs(p.x) < 0.20 && abs(p.y) < 0.30) {
		scene = eclipse(scene, p, pixel + pool * 0.006, pool);
	}
	if (pool > 0.0) {
		vec2 mirror = p * boat.y + lens.xy - vec2(boat.x, -takeoff.y);
		scene = mix(scene, fold_over(scene, mirror, 0.75), pool);
		pool *= smoothstep(0.006, 0.095, -ray.y);
		scene = water_light(scene, floor_pos, -ray.y, ripple, ring, pool);
	}
	scene = fold_over(scene, local, 0.25);
	float light = exp(-length((local - vec2(0.0, 0.19)) * vec2(0.74, 1.15)) * 2.2);
	scene += brass_light() * light * (day ? 0.08 : 0.29);
	scene *= 1.0 - dot(UV - 0.5, UV - 0.5) * (day ? 0.38 : 0.90);
	COLOR = vec4(scene, COLOR.a * exposure(SCREEN_UV, UV.y));
}
