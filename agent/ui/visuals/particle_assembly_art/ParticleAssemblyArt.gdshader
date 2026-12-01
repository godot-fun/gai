shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 accent_color : source_color = vec4(0.28, 0.65, 1.0, 1.0);
uniform vec4 state_color : source_color = vec4(0.55, 0.82, 1.0, 1.0);
uniform float activity : hint_range(0.0, 1.0) = 0.3;
uniform float morph : hint_range(0.0, 1.0) = 1.0;
uniform float event_flash : hint_range(0.0, 1.0) = 0.0;
uniform float form_id = 1.0;
uniform float dark_theme = 1.0;
uniform vec2 viewport_size = vec2(1280.0, 720.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float ring(float radius, float target, float width) {
	return exp(-pow((radius - target) / width, 2.0));
}

void fragment() {
	vec2 aspect = vec2(max(viewport_size.x / max(viewport_size.y, 1.0), 1.0), max(viewport_size.y / max(viewport_size.x, 1.0), 1.0));
	vec2 p = (UV - vec2(0.5)) * aspect;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float time = TIME;

	float breathing = 0.5 + 0.5 * sin(time * 0.85 + form_id * 0.7);
	float core = exp(-radius * radius * mix(18.0, 10.0, activity));
	float inner_halo = exp(-radius * mix(10.0, 6.0, activity)) * (0.55 + 0.45 * breathing);

	float orbit_a = ring(radius, 0.205 + sin(angle * 2.0 + time * 0.28) * 0.018, 0.0065);
	float orbit_b = ring(radius, 0.315 + cos(angle * 3.0 - time * 0.2) * 0.022, 0.0055);
	orbit_a *= 0.5 + 0.5 * sin(angle * 7.0 - time * (0.9 + activity));
	orbit_b *= 0.5 + 0.5 * sin(angle * 11.0 + time * (0.65 + activity * 0.8));

	float spiral_angle = angle + radius * 12.0 - time * (0.3 + activity * 0.5);
	float filament = pow(max(0.0, sin(spiral_angle * 2.0 + noise21(p * 7.0 + time * 0.04) * 2.4)), 9.0);
	filament *= exp(-pow((radius - 0.25) / 0.19, 2.0));

	float dust = step(0.992, hash21(floor((UV * viewport_size) / 5.0) + floor(time * 0.35)));
	dust *= exp(-radius * 2.2) * (0.25 + activity * 0.45);

	float transition_wave = ring(radius, 0.04 + (1.0 - morph) * 0.48, 0.016) * (1.0 - morph);
	float flash_wave = ring(radius, fract(time * 0.42 + form_id * 0.13) * 0.52, 0.012) * event_flash;

	float glow = core * 0.24 + inner_halo * 0.07;
	float structure = orbit_a * 0.15 + orbit_b * 0.11 + filament * 0.085;
	float pulse = transition_wave * 0.18 + flash_wave * 0.2;
	float theme_alpha = mix(0.42, 1.0, dark_theme);
	vec3 color = accent_color.rgb * (glow + structure + dust * 0.16);
	color += state_color.rgb * pulse;
	float alpha = clamp((glow + structure + pulse + dust * 0.1) * theme_alpha, 0.0, 0.34);
	COLOR = vec4(color, alpha);
}
