// Final grade: glow + bloom -> exposure -> ACES -> sRGB -> vignette, then the LDR
// page debris is composited *after* tone mapping, so captured page pixels handed to
// the GPU keep their exact colours. The page is the front layer of the interface: its
// pieces are drawn over the black hole instead of being hidden behind it.
//
// The idle sheet reads the live page under this overlay. Its zero-load
// path leaves empty space transparent. During a pull, the shifted pixels
// replace the original page exactly once, so text never doubles up.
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

#include "res://agent/views/visuals/event_horizon/eh_glass.gdshaderinc"

#include "res://agent/views/visuals/event_horizon/eh_ink.gdshaderinc"
uniform sampler2D ink_index : filter_nearest, repeat_disable;

// Do the removal in source space, before the sheet cracks and slides.
// Every image of a displaced letter then leaves the page at once.
float lift_ink(inout vec3 page, vec2 source_uv, vec2 origin, vec2 scale) {
	int id = int(textureLod(ink_index, source_uv, 0.0).r * 255.0 + 0.5) - 1;
	float vacancy = 0.0;
	if (id >= 0) {
		vec4 clock = texelFetch(ink_data, ivec2(id, 1), 0);
		float age = ink_age(clock);
		if (age > -0.11 && u_glass.z < clock.w + 0.041) {
			vec4 cell = texelFetch(ink_data, ivec2(id, 0), 0);
			vec2 local = (source_uv * u_res - cell.xy) / cell.zw;
			vec3 paper = ink_paper(underlay, origin, scale, cell);
			float stroke = ink_contrast(page, paper);
			vacancy = u_ink_gain * ink_release(age, local, cell, clock.w);
			// Outside the cell, release the anti-halo margin on plain
			// paper only. An adjacent line keeps all of its strokes.
			if (any(greaterThan(abs(local - 0.5), vec2(0.5)))) {
				return vacancy * (1.0 - smoothstep(0.008, 0.07, stroke));
			}
			float stress = 1.0 - smoothstep(0.0, 0.11, abs(age));
			float heal = 1.0 - smoothstep(0.0, 0.022, abs(u_glass.z - clock.w - 0.023));
			page += ink_fire(clock.z) * ((0.31 * stress + 0.24 * heal) * stroke * u_ink_gain);
			page = mix(page, paper, vacancy * smoothstep(0.008, 0.052, stroke));
		}
	}
	return vacancy;
}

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
	vec2 extent = vec2(u_aspect, 1.0) / min(1.0, u_aspect);
	vec2 texel = max(fwidth(UV), vec2(1e-7));
	float pixel = max(texel.x * extent.x, texel.y * extent.y);
	bool strained = u_glass.x > 0.0001;
	Sheet sheet = Sheet(UV, UV, 1.0, vec4(0.0));
	if (strained) {
		sheet = glass_sheet(UV, extent);
	}
	vec2 uv = clamp(sheet.lens + u_shake, vec2(0.0), vec2(1.0));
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
		// A manual replay may start as the sheet is still unbending.
		// Both layers follow the live page until its map returns to UV.
		vec4 back = texture(debris_back_tex, sheet.page);
		col = back.rgb + col * (1.0 - back.a);
		cover = back.a + cover * (1.0 - back.a);
		vec4 front = texture(debris_front_tex, sheet.page);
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

	// The overlay can occupy only part of a scaled window. Map back to
	// the same rect on the live screen, including the stroke mask.
	vec2 source_uv = strained ? clamp(sheet.page, texel, 1.0 - texel) : UV;
	vec2 sample_uv = SCREEN_UV + (source_uv - UV) * SCREEN_PIXEL_SIZE / texel;
	vec3 page = vec3(0.0);
	bool protect = u_idle > 0.0 && u_debris_on < 0.5 && cover > 0.001;
	if (strained || protect) {
		page = textureLod(underlay, sample_uv, 0.0).rgb;
	}
	float vacancy = 0.0;
	if (strained && u_ink_gain > 0.0 && u_debris_on < 0.5) {
		vec2 screen_span = SCREEN_PIXEL_SIZE / texel;
		vacancy = lift_ink(page, source_uv, SCREEN_UV - UV * screen_span, screen_span / u_res);
	}
	if (protect) {
		// Inset panels can have unrelated controls right outside the rect.
		// The screen pyramid blurs over several source texels per level.
		// Shrink the taps as the displaced sample approaches a clip.
		float reach = 1.4;
		float lod = 4.2;
		if (any(lessThan(SCREEN_PIXEL_SIZE / texel, vec2(0.9995)))) {
			vec2 inset = min(source_uv, 1.0 - source_uv) / texel;
			float room = max(0.0, min(inset.x, inset.y) - 1.0);
			reach = min(reach, room);
			lod = min(lod, log2(max(1.0, (room - reach) * 0.125)));
		}
		vec3 nearby = textureLod(underlay, sample_uv, min(lod, 2.25)).rgb;
		vec3 area = textureLod(underlay, sample_uv, lod).rgb;
		vec3 weight = vec3(0.27, 0.56, 0.17);
		float detail = dot(max(abs(page - nearby), 0.86 * abs(page - area)), weight);
		vec2 step_px = reach * SCREEN_PIXEL_SIZE;
		float margin_lod = min(lod, 1.38);
		vec3 margin = abs(page - textureLod(underlay, sample_uv + step_px, margin_lod).rgb);
		margin = max(margin, abs(page - textureLod(underlay, sample_uv - step_px, margin_lod).rgb));
		step_px.y = -step_px.y;
		margin = max(margin, abs(page - textureLod(underlay, sample_uv + step_px, margin_lod).rgb));
		margin = max(margin, abs(page - textureLod(underlay, sample_uv - step_px, margin_lod).rgb));
		float shield = max(smoothstep(0.045, 0.22, detail), 0.87 * smoothstep(0.026, 0.255, dot(margin, weight)));
		// Retain the solid shadow on flat areas. A glyph crossing it
		// stays in front, even at the closest point of the orbit.
		cover *= 1.0 - shield * u_idle * (1.0 - vacancy);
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
	if (strained) {
		vec3 scene = col * cover + page * (1.0 - cover);
		vec3 sheet_color = glass_finish(sheet, UV, extent, scene, pixel);
		COLOR = vec4(sheet_color, 1.0) * clamp(u_cover, 0.0, 1.0);
	} else {
		COLOR = vec4(col * alpha, alpha);
	}
}
