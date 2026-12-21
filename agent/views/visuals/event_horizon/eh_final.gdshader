// Final grade: glow + bloom -> exposure -> ACES -> sRGB -> vignette, then the LDR
// page debris is composited *after* tone mapping, so captured page pixels handed to
// the GPU keep their exact colours. The page is the front layer of the interface: its
// pieces are drawn over the black hole instead of being hidden behind it.
//
// The observatory is a backdrop, not a lid: the pass is premultiplied and its opacity is
// derived from what the black hole actually draws. Where the hole has no light and no
// shadow the pixel stays fully transparent, so the live app page behind the overlay keeps
// its own pixels, its own text and its own icons. Only the hole, its disk, its light and
// the torn page pieces cover anything.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D underlay : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D world_tex : filter_linear, repeat_disable;
uniform sampler2D bloom_tex : filter_linear, repeat_disable;
uniform sampler2D trail_tex : filter_linear, repeat_disable;
uniform sampler2D debris_back_tex : filter_linear, repeat_disable;
uniform sampler2D debris_front_tex : filter_linear, repeat_disable;
uniform sampler2D glow_front_tex : filter_linear, repeat_disable;
uniform vec2 u_res = vec2(1280.0, 720.0);
uniform vec2 u_shake = vec2(0.0);
uniform float u_exposure = 1.0;
uniform float u_bloom_str = 0.045;
uniform float u_trail_gain = 1.0;
uniform float u_ca = 0.0;
uniform float u_vignette = 1.0;
uniform float u_flash = 0.0;
uniform vec3 u_flash_col = vec3(1.0, 0.96, 0.9);
uniform float u_fade = 0.0;
uniform float u_grain = 1.0;
uniform float u_idle = 0.0;
// 0 = only the observatory itself is opaque, 1 = the film covers the whole screen.
uniform float u_fullscreen = 1.0;
// Opacity of the overlay as a whole: 0 lets the page through untouched.
uniform float u_cover = 1.0;
uniform float u_time = 0.0;
uniform float u_debris_on = 0.0;
uniform vec2 u_bh_uv = vec2(0.5);
uniform float u_aspect = 1.777;
uniform float u_lens = 0.0;
uniform float u_einstein = 0.1;
uniform float u_shadow_r = 0.1;
uniform float u_mask_on = 0.0;

vec2 lens_uv(vec2 uv, out float mask) {
	vec2 d = (uv - u_bh_uv) * vec2(u_aspect, 1.0);
	float r2 = max(dot(d, d), 1e-6);
	float th2 = u_einstein * u_einstein * u_lens;
	vec2 src = d - th2 * d / r2;
	float r = sqrt(r2);
	mask = mix(1.0, smoothstep(u_shadow_r * 0.9, u_shadow_r * 1.06, r), u_mask_on);
	return u_bh_uv + src / vec2(u_aspect, 1.0);
}

vec3 hdr_at(vec2 uv) {
	float m;
	vec2 luv = lens_uv(uv, m);
	vec4 w = texture(world_tex, uv);
	vec3 c = w.rgb;
	// behind-the-hole glow + its trails: swallowed by the shadow, hidden by the near disk
	c += texture(trail_tex, luv).rgb * m * (1.0 - w.a) * u_trail_gain;
	c += texture(glow_front_tex, uv).rgb * u_trail_gain;
	// Preserve the black interior while allowing the foreground lane to glow.
	float radius = length((uv - u_bh_uv) * vec2(u_aspect, 1.0)) / max(u_shadow_r, 1e-4);
	float mask = max(smoothstep(0.82, 1.12, radius), smoothstep(0.01, 0.18, w.r));
	c += texture(bloom_tex, uv).rgb * u_bloom_str * mix(1.0, mask, u_idle);
	return c;
}

void fragment() {
	vec2 uv = clamp(UV + u_shake, vec2(0.0), vec2(1.0));
	vec2 cd = uv - 0.5;
	float ca = u_ca * (0.002 + dot(cd, cd) * 0.03);
	vec3 hdr;
	if (u_ca > 0.001) {
		hdr.r = hdr_at(uv + cd * ca).r;
		hdr.g = hdr_at(uv).g;
		hdr.b = hdr_at(uv - cd * ca * 1.2).b;
	} else {
		hdr = hdr_at(uv);
	}
	vec3 col = eh_to_srgb(eh_aces(hdr * u_exposure));

	// vignette on the world only — the page pieces arrive untouched
	vec2 vq = (UV - 0.5) * vec2(1.0, 0.85);
	col *= mix(1.0, 1.0 - smoothstep(0.32, 0.95, length(vq) * 1.2) * 0.75, u_vignette);

	col = mix(col, u_flash_col, clamp(u_flash, 0.0, 1.0));
	col *= 1.0 - u_fade;

	// How much of the page this pixel replaces: the hole's shadow and near disk carry an
	// opaque alpha, bright light (rays, glow, bloom) covers what it burns through, and the
	// torn page pieces cover exactly their own alpha. Everything else stays see-through.
	float cover = clamp(texture(world_tex, uv).a, 0.0, 1.0);
	if (u_debris_on > 0.5) {
		// The page is the *front* layer of the interface: text and icons leave the page in
		// front of the black hole, so they are never cut by the shadow silhouette and never
		// swallowed by the near side of the disk. The hole is the backdrop they fall into.
		vec4 back = texture(debris_back_tex, UV);
		col = back.rgb + col * (1.0 - back.a);
		cover = back.a + cover * (1.0 - back.a);
		vec4 front = texture(debris_front_tex, UV);
		col = front.rgb + col * (1.0 - front.a);
		cover = front.a + cover * (1.0 - front.a);
	}
	float lum = max(col.r, max(col.g, col.b));
	float surface = cover;
	cover = max(cover, clamp(lum * 2.4, 0.0, 1.0));
	if (u_idle > 0.0) {
		// A faint, hot strand transmits more of a light page than an opaque
		// surface. Keep its emitted energy when premultiplying by this alpha.
		float opacity = mix(cover, max(surface, smoothstep(0.0, 0.74, lum)), u_idle);
		col *= cover / max(opacity, 0.0001);
		cover = opacity;
	}

	// Let page strokes keep their original colour. Measure contrast on
	// two scales and leave a small, softer margin beside each stroke so
	// a passing arc cannot wash it out. Only coverage changes here.
	if (u_idle > 0.0 && u_debris_on < 0.5 && cover > 0.001) {
		vec3 page = textureLod(underlay, SCREEN_UV, 0.0).rgb;
		vec3 nearby = textureLod(underlay, SCREEN_UV, 2.25).rgb;
		vec3 area = textureLod(underlay, SCREEN_UV, 4.2).rgb;
		vec3 weight = vec3(0.27, 0.56, 0.17);
		float detail = dot(max(abs(page - nearby), 0.86 * abs(page - area)), weight);
		vec2 step_px = 1.40 * SCREEN_PIXEL_SIZE;
		vec3 margin = abs(page - textureLod(underlay, SCREEN_UV + step_px, 1.38).rgb);
		margin = max(margin, abs(page - textureLod(underlay, SCREEN_UV - step_px, 1.38).rgb));
		step_px.y = -step_px.y;
		margin = max(margin, abs(page - textureLod(underlay, SCREEN_UV + step_px, 1.38).rgb));
		margin = max(margin, abs(page - textureLod(underlay, SCREEN_UV - step_px, 1.38).rgb));
		float shield = max(smoothstep(0.045, 0.22, detail), 0.87 * smoothstep(0.026, 0.255, dot(margin, weight)));
		// Retain the solid shadow on flat areas. A glyph crossing it
		// stays in front, even at the closest point of the orbit.
		cover *= 1.0 - shield * u_idle;
	}

	// 1 while the film owns the screen (blackout reaches pure black), content-driven while
	// the observatory is only the backdrop of the interface.
	float alpha = mix(cover, 1.0, clamp(u_fullscreen, 0.0, 1.0)) * clamp(u_cover, 0.0, 1.0);

	// Grain only where something is drawn: premultiplied output must not sprinkle noise
	// over the untouched page.
	float g = eh_hash12(UV * u_res + fract(u_time * 13.7) * 341.0) - 0.5;
	float grain_mask = alpha * (1.0 - u_fade);
	col += g * u_grain * 0.028 * (0.35 + 0.65 * (1.0 - col)) * grain_mask;
	col += vec3((eh_hash12(UV * u_res + 0.5) - 0.5) / 255.0) * grain_mask;
	COLOR = vec4(col * alpha, alpha);
}
