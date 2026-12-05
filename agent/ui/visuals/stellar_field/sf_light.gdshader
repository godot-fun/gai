shader_type canvas_item;
render_mode blend_add, unshaded;

#include "res://agent/ui/visuals/stellar_field/sf_common.gdshaderinc"

// STELLAR FIELD cinema *light*: bloom off the bright arms, the photon ring around the horizon, the
// detonation shockwave, the anamorphic streak and the white hit. It only ever adds light, so
// the interface behind it keeps its contrast and stays readable.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5, 0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float ring_boost = 0.0;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform float flare = 0.0;
uniform float exposure = 1.0;
uniform float flash = 0.0;
uniform float bloom_strength = 1.0;
uniform float fade = 1.0;

// Cheap bloom: the backbuffer copy carries mipmaps, so a few wide taps give the glow the
// additive particles would otherwise need a full down/up chain for.
vec3 sf_bloom(vec2 uv) {
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	for (int level = 2; level <= 6; level++) {
		float lod = float(level);
		vec3 tap = textureLod(screen_texture, clamp(uv, vec2(0.002), vec2(0.998)), lod).rgb;
		float luma = dot(tap, vec3(0.299, 0.587, 0.114));
		float k = (1.0 + lod) * 0.35;
		sum += max(tap - vec3(0.30 + luma * 0.45), vec3(0.0)) * k;
		weight += k;
	}
	return sum / max(weight, 0.001);
}

void fragment() {
	vec2 aspect = vec2(resolution.x / resolution.y, 1.0);
#ifdef SF_INK
	// Light theme: additive light adds nothing to white, and a bloom would only smear the frame
	// grey. The cinema light therefore becomes ink and keeps the structures that still read as
	// shapes: the photon ring, the hot rim and the detonation shockwave.
	vec3 ink = vec3(0.0);
	if (hole_strength > 0.001) {
		vec2 d = (SCREEN_UV - hole_center) * aspect;
		float r = length(d);
		float rs = hole_radius;
		float ring = exp(-pow((r - rs * 1.05) / (rs * 0.06), 2.0)) * 0.85;
		float rim = exp(-pow((r - rs * 1.30) / (rs * 0.30), 2.0)) * 0.45;
		ink += vec3(1.0, 0.74, 0.44) * (ring + rim) * ring_boost;
	}
	if (shock_strength > 0.001) {
		float r = length((SCREEN_UV - hole_center) * aspect);
		float shock = exp(-pow((r - shock_radius) / max(shock_radius * 0.16, 0.004), 2.0)) * shock_strength;
		ink += vec3(1.0, 0.80, 0.55) * shock * 0.85;
	}
	vec3 hue = mix(vec3(0.24, 0.16, 0.30), vec3(0.36, 0.17, 0.09), clamp(shock_strength, 0.0, 1.0));
	COLOR = vec4(hue, clamp(dot(ink, vec3(0.31, 0.45, 0.24)) * exposure * fade, 0.0, 0.85));
#else
	vec3 light = sf_bloom(SCREEN_UV) * bloom_strength;

	// Photon ring and the hot rim of the disk.
	if (hole_strength > 0.001) {
		vec2 d = (SCREEN_UV - hole_center) * aspect;
		float r = length(d);
		float rs = hole_radius;
		float ring = exp(-pow((r - rs * 1.05) / (rs * 0.05), 2.0)) * 0.75 + exp(-pow((r - rs * 1.09) / (rs * 0.18), 2.0)) * 0.55;
		light += vec3(1.0, 0.82, 0.52) * ring * ring_boost;
		float rim = exp(-pow((r - rs * 1.35) / (rs * 0.5), 2.0)) * pow(max(1.0 - abs(d.y) / (rs * 1.6), 0.0), 3.0);
		light += vec3(1.0, 0.72, 0.38) * rim * ring_boost * 0.55;
	}

	// Shockwave: a thin expanding ring of light.
	if (shock_strength > 0.001) {
		float r = length((SCREEN_UV - hole_center) * aspect);
		float shock = exp(-pow((r - shock_radius) / max(shock_radius * 0.14, 0.004), 2.0)) * shock_strength;
		light += vec3(1.0, 0.94, 0.86) * shock * 0.55;
	}

	// Anamorphic flare and its halo.
	if (flare > 0.001) {
		vec2 d = (SCREEN_UV - hole_center) * aspect;
		float streak = exp(-abs(d.y) * 90.0) * exp(-abs(d.x) * 2.2);
		float halo = exp(-length(d) * 3.2);
		light += vec3(0.55, 0.72, 1.0) * streak * flare * 0.32;
		light += vec3(0.45, 0.62, 1.0) * halo * flare * 0.12;
	}

	light += vec3(1.0, 0.97, 0.92) * flash * 0.30;
	COLOR = vec4(light * exposure * fade, 1.0);
#endif
}
