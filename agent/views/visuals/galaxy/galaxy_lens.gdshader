shader_type canvas_item;

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"

// GALAXY gravitational lens — port of the lens pass in `src/shaders/postShaders.ts`
// (`lensFrag`): an Einstein-ring deflection, the event-horizon shadow, the detonation
// shockwave warp and the pointer's own micro-lens.
//
// This is the only pass that replaces pixels, so it composites back **only inside a soft
// disk around the horizon**: outside that disk the interface, its text and its buttons are
// never touched.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5, 0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform vec2 pointer = vec2(0.5, 0.5);
uniform float pointer_strength = 0.0;
uniform float fade = 1.0;

vec3 sample_frame(vec2 uv) {
	return texture(screen_texture, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
}

void fragment() {
	vec2 aspect = vec2(resolution.x / max(resolution.y, 1.0), 1.0);
	// UV belongs to the effect rect. Only convert to screen space when sampling.
	vec2 uv = UV;
	vec2 rect_scale = SCREEN_PIXEL_SIZE / max(fwidth(UV), vec2(1e-7));
	vec2 warped = uv;
	float mask = 0.0;

	float rs = hole_radius;
	float shock = 0.0;

	// --- event horizon: bend the frame around the hole, then swallow the inside
	if (hole_strength > 0.001 && rs > 1e-4) {
		vec2 d = (uv - hole_center) * aspect;
		float r = max(length(d), 1e-4);
		vec2 n = d / r;
		// Einstein deflection: space is pushed away from the horizon, and the frame around
		// it is compressed into a ring. Never sample across the centre: that folds the
		// shadow into spokes.
		float bend = (rs * rs) / max(r, rs * 0.35);
		bend *= smoothstep(rs * 1.05, rs * 2.0, r);
		vec2 bent = d + n * min(bend, 0.14);
		shock = shock_strength * gaussian((r - shock_radius) / (0.03 + shock_radius * 0.05));
		bent += n * shock * 0.05;
		warped += (bent - d) / aspect;
		mask = hole_strength * (1.0 - smoothstep(rs * 1.3, rs * 3.2, r));
	}

	// --- the pointer is a small gravity well of its own
	if (pointer_strength > 0.001) {
		vec2 d = (uv - pointer) * aspect;
		float r = max(length(d), 1e-4);
		float k = pointer_strength * exp(-r * r / 0.012);
		vec2 bent = d * (1.0 - 0.55 * k);
		warped += (bent - d) / aspect;
		mask = max(mask, pointer_strength * 0.8 * (1.0 - smoothstep(0.0, 0.09, r)));
	}

	// --- chromatic aberration grows with the bend, as in a real lens
	float ca = shock * 0.012 + hole_strength * 0.003 * exp(-length((uv - hole_center) * aspect) / max(rs * 3.0, 1e-3));
	vec2 cav = normalize((uv - hole_center) * aspect + 1e-5) * ca / aspect;
	warped = SCREEN_UV + (warped - uv) * rect_scale;
	cav *= rect_scale;
	vec3 col;
	col.r = sample_frame(warped + cav).r;
	col.g = sample_frame(warped).g;
	col.b = sample_frame(warped - cav).b;

	// --- the horizon itself is black
	if (hole_strength > 0.001 && rs > 1e-4) {
		vec2 d = (uv - hole_center) * aspect;
		float r = length(d);
		float shadow = (1.0 - smoothstep(rs * 0.92, rs * 1.04, r)) * hole_strength;
		col = mix(col, vec3(0.0), shadow);
	}

	COLOR = vec4(col, clamp(mask, 0.0, 1.0) * fade);
}
