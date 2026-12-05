shader_type canvas_item;
render_mode blend_add, unshaded;

#include "res://agent/ui/visuals/stellar_field/sf_common.gdshaderinc"

// Deep space *light* behind the STELLAR FIELD particles: distant stars sampled along the view
// ray, a faint galactic band and its dust lanes. It adds light and paints no background, so
// the interface underneath stays readable — only the stars and the gas sit in front of it.

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 center = vec2(640.0, 360.0);
uniform float focal = 640.0;
uniform float time = 0.0;
uniform float seed = 0.0;
uniform float fade = 1.0;
uniform float energy = 0.7;
uniform float collapse = 0.0;
uniform float exposure = 1.0;
uniform vec2 shake = vec2(0.0);

float sf_sky_stars(vec3 dir, float density, float cutoff) {
	vec2 sky = vec2(atan(dir.z, dir.x), asin(clamp(dir.y, -1.0, 1.0)));
	vec2 uv = sky * density;
	vec2 cell = floor(uv);
	vec2 local = fract(uv);
	float h = sf_hash13(vec3(cell, density));
	if (h < cutoff) {
		return 0.0;
	}
	vec2 position = vec2(sf_hash13(vec3(cell, 3.1)), sf_hash13(vec3(cell, 7.7))) * 0.6 + 0.2;
	float d = length(local - position);
	float lit = 1.0 - smoothstep(0.0, 0.045, d);
	float brightness = pow(sf_hash13(vec3(cell, 11.3)), 2.2);
	return lit * brightness;
}

void fragment() {
	vec2 px = SCREEN_UV * resolution - center - shake;
	vec2 ndc = px / focal;
	vec3 dir = normalize(cam_right * ndc.x + cam_up * (-ndc.y) + cam_forward);

	float band = exp(-pow(dot(dir, normalize(vec3(0.35, 0.82, 0.45))) * 2.6, 2.0));

	// Everything below is light, never a background: the interface shows through.
	vec3 light = vec3(0.0);

	// Galactic band with absorbing dust lanes.
	float cloud = sf_fbm3(dir * 2.4 + vec3(seed * 2.0, time * 0.006, 0.0));
	float lanes = sf_fbm3(dir * 6.1 + vec3(seed + 13.0, -time * 0.004, 0.0));
	float dust = smoothstep(0.35, 0.85, cloud) * (0.35 + band * 0.9);
	vec3 nebula = mix(vec3(0.03, 0.06, 0.16), vec3(0.10, 0.08, 0.15), cloud);
	nebula += vec3(0.10, 0.12, 0.22) * band * 0.6;
	light += nebula * dust * (0.35 + energy * 0.55);
	light *= 1.0 - smoothstep(0.5, 0.8, lanes) * (0.35 + band * 0.4);

	// Distant stars in two depths, the near run twinkling slowly.
	float near = sf_sky_stars(dir + vec3(0.002, 0.001, 0.0) * time, 190.0, 0.86);
	float far = sf_sky_stars(dir, 96.0, 0.72);
	float twinkle = 0.75 + 0.25 * sin(time * 1.7 + near * 40.0);
	light += vec3(0.80, 0.88, 1.0) * near * 0.95 * twinkle;
	light += vec3(0.62, 0.72, 1.0) * far * 0.55;

	// The collapse swallows the sky: all light falls toward the horizon.
	light *= mix(1.0, 0.18, collapse * 0.85) * exposure * fade;
#ifdef SF_INK
	// Light theme: the sky can only be ink. The band is all but dropped — a dark wash over white
	// chat reads as a dirty screen — so what is left is faint dust and the brighter specks.
	float sky = dot(light, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(vec3(0.20, 0.24, 0.38), clamp(sky * 2.2, 0.0, 0.24));
#else
	COLOR = vec4(light, 1.0);
#endif
}
