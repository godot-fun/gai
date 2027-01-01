shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform sampler2D background_layer : repeat_disable, filter_linear;
uniform sampler2D panel_layer : repeat_disable, filter_linear;
uniform sampler2D ownership : repeat_disable, filter_linear;
uniform mat3 back_map;
uniform mat3 panel_map;
uniform mat3 text_map;
uniform mat3 icon_map;
uniform vec4 clear_color : source_color;
uniform vec4 tint : source_color;
uniform vec4 secondary : source_color;
uniform vec4 pearl : source_color;
uniform bool light_theme;
uniform bool has_text;
uniform bool has_icons;
uniform float opening;
uniform float sweep;

struct Sheet {
	vec2 uv;
	float dist;
	vec2 dx;
	vec2 dy;
};

Sheet project_sheet(mat3 inverse_view, vec2 point, vec2 pixel) {
	vec3 plane = inverse_view * vec3(point, 1.0);
	vec2 p = plane.xy / max(plane.z, 0.001);
	vec2 size = 1.0 / pixel;
	vec2 delta = (abs(p) - 0.5) * size;
	float radius = min(size.x, size.y) * 0.016 * opening;
	vec2 q = delta + radius;
	float distance_px = min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float density = max(1.0, max(length(dx * size), length(dy * size)));
	return Sheet(p + 0.5, distance_px / density, dx, dy);
}

float coverage(Sheet sheet) {
	float edge = 0.5 + 0.17 * opening;
	return 1.0 - smoothstep(-edge, edge, sheet.dist);
}

// The viewport textures contain premultiplied color. Nothing in these two
// textures contains glyphs, so lifting type never leaves a blurred copy.
vec3 over(vec3 base, vec4 paint) {
	return base * (1.0 - paint.a) + paint.rgb;
}

vec3 background_at(vec2 uv) {
	return over(clear_color.rgb, textureLod(background_layer, uv, 0.0));
}

// Recover the least opaque foreground that reproduces a composited pixel.
// For every channel 0 <= delta + alpha * base <= alpha. This also recovers
// antialiased edges and colored ink on both light and dark backgrounds.
vec4 separate(vec3 pixel, vec3 base) {
	vec3 delta = pixel - base;
	// Blending into the extra RGBA8 target can round by one code value.
	// Keep that quantization noise from becoming ink on a different plane.
	delta *= mix(1.0, smoothstep(0.004, 0.012, visual_peak(abs(delta))), smoothstep(0.0, 0.04, opening));
	vec3 a = max(delta / max(1.0 - base, vec3(0.001)), -delta / max(base, vec3(0.001)));
	float alpha = clamp(visual_peak(a), 0.0, 1.0);
	return vec4(delta + alpha * base, alpha);
}

// At a boundary, bilinear filtering the source first would carry half an
// icon texel into a neighbouring caption. Resolve ownership before filtering.
vec2 owner_at(inout vec2 uv) {
	vec2 role = textureLod(ownership, uv, 0.0).rg;
	if (any(greaterThan(role * (1.0 - role), vec2(0.0)))) {
		vec2 size = vec2(textureSize(ownership, 0));
		uv = (floor(uv * size) + 0.5) / size;
		role = textureLod(ownership, uv, 0.0).rg;
	}
	return role;
}

// Only the owner of a pixel may consume its residual. Pixels outside ink
// regions (e.g. scrollbars, custom drawings) stay on the panel plane.
vec4 ink_at(vec2 uv, vec2 channel) {
	float owned = dot(owner_at(uv), channel);
	if (owned < 0.5) {
		return vec4(0.0);
	}
	vec3 base = over(background_at(uv), textureLod(panel_layer, uv, 0.0));
	return separate(textureLod(ui, uv, 0.0).rgb, base);
}

vec4 lettering(Sheet sheet, vec2 channel) {
	// Filter the isolated paint, never the original screen across a boundary.
	vec2 a = (sheet.dx + sheet.dy) * (0.24 * opening);
	vec2 b = (sheet.dx - sheet.dy) * (0.24 * opening);
	vec4 ink = (ink_at(sheet.uv + a, channel) + ink_at(sheet.uv - a, channel)
			+ ink_at(sheet.uv + b, channel) + ink_at(sheet.uv - b, channel)) * 0.25;
	ink *= 1.0 + (1.0 - ink.a) * 0.34 * opening;
	return ink * coverage(sheet);
}

vec3 panel_at(vec3 under, vec2 uv, vec2 offset) {
	vec2 role = owner_at(uv);
	vec4 coat = textureLod(panel_layer, uv, 0.0);
	vec3 surface = over(under, coat);
	if (max(role.r, role.g) < 0.5) {
		vec3 base = over(background_at(uv), coat);
		surface = over(surface, separate(textureLod(ui, uv, 0.0).rgb, base));
	}
	vec4 side = textureLod(panel_layer, uv - offset, 0.0);
	float edge = smoothstep(0.003, 0.20, length(coat - side));
	return mix(surface, tint.rgb, opening * (0.08 * coat.a + 0.27 * edge));
}

vec3 rim(vec3 under, Sheet sheet, vec3 color, float amount) {
	float dist = abs(sheet.dist);
	float edge = 1.0 - smoothstep(0.0, 1.45, dist);
	float shine = 1.0 - smoothstep(0.0, 0.16, abs(sheet.uv.x - 0.36 * sheet.uv.y - sweep));
	float corner = smoothstep(0.41, 0.49, min(abs(sheet.uv.x - 0.5), abs(sheet.uv.y - 0.5)));
	vec3 light = mix(color, vec3(1.0), shine * 0.75);
	float strength = mix(amount, 0.96, corner + (1.0 - corner) * shine);
	under = mix(under, color, 0.17 * opening * strength * exp(-dist * 0.22));
	return mix(under, light, opening * strength * edge);
}

void fragment() {
	vec2 point = UV - 0.5;
	vec2 px = SCREEN_PIXEL_SIZE;
	Sheet back = project_sheet(back_map, point, px);
	Sheet panel = project_sheet(panel_map, point, px);
	Sheet text = project_sheet(text_map, point, px);
	Sheet icon = project_sheet(icon_map, point, px);
	float glow = 1.0 - smoothstep(0.0, 0.73, length(point));
	vec3 result = mix(paper.rgb * (light_theme ? 0.94 : 0.36), secondary.rgb, 0.085 * glow);

	if (back.dist < 1.0) {
		vec3 field = background_at(back.uv);
		vec2 cell = fract(back.uv / (px * 21.0)) - 0.5;
		float dot_light = 1.0 - smoothstep(0.02, 0.107, length(cell));
		field = mix(field, secondary.rgb, opening * (0.08 + 0.20 * dot_light));
		result = mix(result, field, coverage(back));
	}
	result = rim(result, back, secondary.rgb, 0.75);

	if (panel.dist < 1.0) {
		vec2 a = (panel.dx + panel.dy) * (0.25 * opening);
		vec2 b = (panel.dx - panel.dy) * (0.25 * opening);
		vec2 side = px * 2.4;
		vec3 surface = 0.25 * (panel_at(result, panel.uv + a, side) + panel_at(result, panel.uv - a, side)
				+ panel_at(result, panel.uv + b, side) + panel_at(result, panel.uv - b, side));
		result = mix(result, surface, coverage(panel));
	}
	result = rim(result, panel, tint.rgb, 0.35);

	if (has_icons && icon.dist < 1.0) {
		vec4 marks = lettering(icon, vec2(0.0, 1.0));
		marks.rgb = mix(marks.rgb, tint.rgb * marks.a, 0.56 * opening);
		marks *= 1.0 + (1.0 - marks.a) * 0.75 * opening;
		result = over(result, marks);
	}
	if (has_icons) {
		result = rim(result, icon, tint.rgb, 0.18);
	}

	if (has_text && text.dist < 1.0) {
		result = mix(result, paper.rgb, opening * coverage(text) * 0.55);
		result = over(result, lettering(text, vec2(1.0, 0.0)));
	}
	if (has_text) {
		result = rim(result, text, pearl.rgb, 0.54);
	}
	COLOR = vec4(result, COLOR.a);
}
