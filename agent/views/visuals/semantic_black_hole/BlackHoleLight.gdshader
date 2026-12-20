shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/semantic_black_hole/BlackHoleCommon.gdshaderinc"

// Only the private canvas is sampled. The application never enters the bloom chain.
uniform sampler2D field : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D grains : filter_linear_mipmap, repeat_enable;
uniform bool light_theme = false;

// Diffraction around an orbiting knot. The aperture stays horizontal even while
// the disk rolls. The pulse is local to the source, never a whole-canvas flash.
vec3 glint(vec2 q, float px, vec3 color) {
	vec2 d = abs(q);
	float star = exp(-length(d) * 430.0) * 4.7;
	star += exp(-length(d) * 90.0) * 0.78;
	star += exp(-d.y / max(px * 0.66, 0.0007) - d.x * 18.0) * 0.55;
	star += exp(-d.x / max(px * 0.75, 0.0010) - d.y * 116.0) * 0.55;
	return color * star + vec3(bell(length(d) * 190.0));
}

// Matter falls in, a point source flares, then the last light overtakes the debris.
vec3 release_light(vec2 p, float px) {
	float r = length(p);
	float pulse = ignition();
	float after = clamp((completion - 0.574) / 0.426, 0.0, 1.0);
	float wave = 0.67 * (1.0 - exp(-3.1 * after));
	vec3 tint = finale_color();
	vec3 light = glint(p * 0.27, px, tint) * pulse * 2.87;
	light += tint * pulse * (2.76 * exp(-r * 32.0) + 0.73 * exp(-r * 9.0));
	float fade = 1.0 - smoothstep(0.19, 0.96, after);
	// The first shell propagates along the original disk. A slower, almost
	// spherical front catches the filaments where the two shells intersect.
	vec2 plane = to_disk(p) * vec2(1.0, 2.87);
	float surface = length(plane);
	vec2 spoke = plane / max(surface, 0.0001);
	vec2 curl = textureLod(grains, spoke * 0.083 - after * 0.036, 0.0).rg - 0.5;
	float dust = textureLod(grains, spoke * 0.24 + curl * 0.04 + surface * 0.21, 0.0).b;
	float distance_to_front = surface - wave + wave * (0.045 * curl.x + 0.011 * dust);
	float edge = exp(-abs(distance_to_front) * 102.0) * (0.87 + 1.68 * curl.y);
	float thread = bell((distance_to_front + wave * (0.033 + 0.062 * curl.y)) / max(0.0031, px * 1.8));
	float spray = (0.71 * thread + 0.34 * bell(distance_to_front * 21.0)) * dust;
	float arc = exp(-abs(r - wave * 0.81) * 141.0) * (0.48 + 0.80 * curl.x);
	vec3 plasma = mix(ice(), tint, smoothstep(-0.35, 0.56, -spoke.x + curl.y));
	vec3 debris = mix(plasma, tint, error_completion) * (edge + spray) + mix(ice(), tint, error_completion) * arc;
	light += debris * fade * smoothstep(0.0, 0.10, after);
	light += glint(p, px, tint) * smoothstep(0.01, 0.32, after) * fade;
	return light;
}

vec4 develop(vec3 light, float shadow) {
	vec3 film = 1.0 - exp(-light);
	float value = peak(film);
	vec3 hue = film / max(value, 0.0001);
	if (light_theme) {
		float density = peak(light);
		vec3 ink = hue * vec3(0.72, 0.59, 0.68) + vec3(0.029, 0.025, 0.057);
		ink = mix(ink, vec3(1.0, 0.985, 0.95), smoothstep(1.47, 5.2, density));
		float opacity = 1.0 - exp(-density * 1.61);
		return vec4(mix(ink, vec3(0.008, 0.015, 0.041), shadow * (1.0 - opacity)), max(opacity, shadow * 0.93));
	}
	float alpha = max(value, shadow * 0.85);
	return vec4(film / max(0.0001, alpha), min(alpha, 0.96));
}

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	float bias = log2(1.0 / (px * 800.0));
	vec3 raw = textureLod(field, SCREEN_UV, 0.0).rgb;
	vec3 light = -log(max(vec3(0.001), 1.0 - raw)) * 1.65;
	vec3 halo = textureLod(field, SCREEN_UV, 1.9 + bias).rgb * 0.29;
	halo += textureLod(field, SCREEN_UV, 3.4 + bias).rgb * 0.48;
	halo += textureLod(field, SCREEN_UV, 4.9 + bias).rgb * 0.58;
	halo += textureLod(field, SCREEN_UV, 6.1 + bias).rgb * 0.67;
	float d = length(p) - horizon;
	float shadow = 1.0 - smoothstep(-px, px, d);
	float mask = smoothstep(0.0, 0.36, age) * (1.0 - smoothstep(0.52, 0.6, completion));
	light += halo * (0.47 + 0.21 * reasoning_density) * smoothstep(-0.42 * horizon, 0.022, d);
	if (abs(d) < 0.25 && mask > 0.0) {
		vec2 knot = rotate_by(axis, orbit_time * 0.9);
		vec3 hue = mix(vec3(1.0, 0.38, 0.10), ice(), 0.5 + 0.5 * knot.x);
		float strength = (0.34 + 0.66 * reasoning_density) * (0.73 + 0.27 * cos(age * 4.2));
		light += glint(p - knot * horizon, px, hue) * mask * strength;
	}
	float gate_visibility = 1.0 - smoothstep(0.0, 0.26, completion);
	if (gate_open > 0.002) {
		float r = length(p - gate);
		float interior = 1.0 - smoothstep(0.018, 0.040, r / gate_open);
		shadow = max(shadow, interior * gate_open * gate_visibility);
		light *= 1.0 - interior * gate_open * gate_visibility * 0.94;
	}
	if (success_return > 0.0) {
		vec2 q = p - transfer_point(gate, return_progress);
		light += glint(q, px, success_color.rgb) * success_return * gate_visibility * 1.95;
	}
	for (int i = 0; i < 2; i++) {
		vec4 echo = echoes[i];
		if (echo.w > 0.0) {
			vec2 q = p - transfer_point(echo.xy, echo.z);
			light += glint(q * 1.32, px, success_color.rgb) * echo.w;
		}
	}
	if (completion > 0.51) {
		light += release_light(p, px);
	}
	COLOR = develop(light, shadow * mask);
}
