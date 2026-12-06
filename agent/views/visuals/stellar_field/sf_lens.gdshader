shader_type canvas_item;

#include "res://agent/views/visuals/stellar_field/sf_common.gdshaderinc"

// STELLAR FIELD gravitational lens. It reads the frame and bends it around the horizon, then
// composites the result back **only inside a soft disk around the hole**: the rest of the
// frame (interface, buttons, text) is left untouched, so the black hole bends the universe
// and the app around it without covering the app.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5, 0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform vec2 pointer = vec2(0.5, 0.5);
uniform float pointer_strength = 0.0;
uniform float fade = 1.0;

vec3 sf_sample(vec2 uv) {
	return texture(screen_texture, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
}

void fragment() {
	vec2 aspect = vec2(resolution.x / resolution.y, 1.0);
	vec2 uv = SCREEN_UV;
	vec2 warped = uv;
	float mask = 0.0;

	// --- event horizon: bend everything outward, then swallow the inside
	if (hole_strength > 0.001) {
		vec2 d = (uv - hole_center) * aspect;
		float r = max(length(d), 0.0001);
		float rs = hole_radius;
		vec2 dir = d / r;
		float bend = hole_strength * (rs * rs) / max(r, rs * 0.35);
		// Nothing to bend inside the shadow: sampling there would fold the disk into spokes.
		bend *= smoothstep(rs * 0.96, rs * 1.45, r);
		warped += (dir * min(bend, 0.6)) / aspect;
		mask = hole_strength * (1.0 - smoothstep(rs * 1.2, rs * 2.9, r));
	}

	// --- the pointer is a small lens of its own
	if (pointer_strength > 0.001) {
		vec2 d = (uv - pointer) * aspect;
		float r = max(length(d), 0.0001);
		float bend = pointer_strength * 0.0022 * exp(-r * r / 0.010);
		warped += ((d / r) * bend) / aspect;
		mask = max(mask, pointer_strength * 0.55 * (1.0 - smoothstep(0.0, 0.07, r)));
	}

	// --- chromatic aberration grows with the bend
	float aberration = 0.0016 * hole_strength;
	vec2 offset = (uv - 0.5) * aberration;
	vec3 col;
	col.r = sf_sample(warped + offset).r;
	col.g = sf_sample(warped).g;
	col.b = sf_sample(warped - offset).b;

	if (hole_strength > 0.001) {
		vec2 d = (uv - hole_center) * aspect;
		float r = length(d);
		float shadow = (1.0 - smoothstep(hole_radius * 0.92, hole_radius * 1.04, r)) * hole_strength;
		col = mix(col, vec3(0.0), shadow);
	}

	COLOR = vec4(col, clamp(mask, 0.0, 1.0) * fade);
}
