shader_type canvas_item;
render_mode blend_add, unshaded;

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"

// GALAXY light — the additive half of `src/gpu/PostFX.ts` (anamorphic streak, bloom, white
// hit) together with the photon ring from `lensFrag`.
//
// The original renders its own opaque frame and grades it globally with ACES, vignette and
// grain. An agent overlay may not grade the interface behind it, so every grade here is
// additive: light is only ever added, never subtracted, and the shadow of the horizon lives
// in the masked lens pass instead.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5, 0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform float flare = 0.0;
uniform float flash = 0.0;
uniform float exposure = 1.0;
uniform float bloom_strength = 1.0;
uniform float uTime = 0.0;
uniform float fade = 1.0;

// Cheap bloom: the backbuffer copy carries mipmaps, so a few wide taps give the glow the
// original gets from UnrealBloomPass.
vec3 bloom(vec2 uv) {
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	// the stars are one to three pixels wide, so the bright pass has to start at mip 0 and
	// reach up the chain: that is what turns a swarm of points into the original's glow
	for (int level = 0; level <= 3; level++) {
		float lod = float(level);
		vec3 tap = textureLod(screen_texture, clamp(uv, vec2(0.002), vec2(0.998)), lod).rgb;
		float luma = dot(tap, vec3(0.299, 0.587, 0.114));
		float k = 1.0 / (1.0 + lod * 1.6);
		sum += max(tap - vec3(0.30 + luma * 0.2), vec3(0.0)) * k;
		weight += k;
	}
	// a star glows; a big bright region is already bright. Without this the collapsed
	// swarm blooms into a flat grey haze across the whole frame.
	float local = dot(textureLod(screen_texture, clamp(uv, vec2(0.002), vec2(0.998)), 4.0).rgb, vec3(0.299, 0.587, 0.114));
	return sum / max(weight, 0.001) * 2.2 * (1.0 - smoothstep(0.10, 0.34, local));
}

void fragment() {
	vec2 uv = UV;
	float aspect = resolution.x / max(resolution.y, 1.0);
	vec2 d = (uv - hole_center) * vec2(aspect, 1.0);
	float r = length(d);
	vec2 n = d / max(r, 1e-4);
	vec3 col = vec3(0.0);

	// bloom off everything bright in the frame (the stars are additive, so they are the light)
	col += min(bloom(uv) * bloom_strength, vec3(0.5));

	// photon ring + halo: the lens draws the shadow, this is the light that escapes it
	float rs = hole_radius;
	float strength = hole_strength;
	if (rs > 1e-4 && strength > 0.001) {
		float flicker = 0.9 + 0.1 * sin(uTime * 7.0 + atan(n.y, n.x) * 3.0);
		float ring = exp(-pow((r - rs * 1.1) / (rs * 0.05 + 0.0008), 2.0)) * strength * flicker;
		float halo = exp(-pow((r - rs * 1.25) / (rs * 0.35), 2.0)) * strength * 0.18;
		float breath = exp(-r * r / max(rs * rs * 9.0, 1e-6)) * strength * 0.10;
		col += vec3(1.0, 0.78, 0.48) * (ring * 1.05 + halo * 0.8 + breath);
	}

	// detonation shockwave
	float sh = shock_strength * exp(-pow((r - shock_radius) / (0.03 + shock_radius * 0.05), 2.0));
	col += vec3(1.0, 0.86, 0.66) * sh * 0.35;

	// anamorphic streak: a cool horizontal flare from the brightest light
	// only a bright source flares: a calm galaxy has no anamorphic streak across it
	float streak = exp(-abs(d.y) / (0.010 + rs * 0.4)) * exp(-abs(d.x) / 0.5);
	float streak_gate = clamp(strength * 1.5 + flash * 2.0 + bloom_strength - 0.55, 0.0, 1.0);
	col += vec3(0.38, 0.62, 1.0) * streak * flare * 0.35 * streak_gate;
	float core = exp(-r * r / max(rs * rs * 2.4, 1e-6));
	col += vec3(1.0, 0.92, 0.82) * core * flare * 0.45;

	// white hit: radial, so a detonation never washes the interface out
	col += vec3(1.0, 0.9, 0.78) * flash * 0.5 * exp(-r * r * 5.0);

	// film grain, additive so it never darkens text
	col += vec3((hash21(uv * 1024.0 + fract(uTime * 13.7) * 91.0) - 0.5) * 0.02);

	COLOR = vec4(col * exposure * fade, 1.0);
}
