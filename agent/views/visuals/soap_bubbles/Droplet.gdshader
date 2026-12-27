shader_type canvas_item;

uniform float extent;
uniform bool pendant;
uniform vec2 neck; // length in drop radii, fraction of the waist still open
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// Each canvas rectangle is a single droplet. Keep the glint inside its silhouette.
void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * extent;
	q.y -= (1.0 - UV.y) * neck.x;
	float r = length(q);
	// A flared neck narrows between the meniscus and the spherical bead.
	// A free drop and the entire rupture spray skip this branch.
	if (neck.x > 0.0) {
		float along = clamp(-q.y, 0.0, neck.x);
		float t = along / neck.x - 0.64;
		float open = sqrt(neck.y);
		float width = open * (0.46 + 1.1 * t * t);
		float stem = length(vec2(q.x, q.y + along)) - width;
		// The rounded junction follows the waist all the way to pinch-off.
		float blend = max(0.001, 0.52 * open);
		float join = max(0.0, 1.0 - abs(r - 1.0 - stem) / blend);
		r = min(r, 1.0 + stem) - 0.25 * blend * join * join;
	}
	float edge = clamp(fwidth(r), 0.01, 0.55);
	float opacity = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, r);
	if (opacity <= 0.0) {
		discard;
	}
	// Only a few pixels per drop. Avoid a mipmap chain when the last film is gone.
	// Four bilinear taps cover all eight immediate neighbours plus eight
	// farther pixels. A regular diagonal pattern can miss small glyphs entirely.
	vec2 offset = vec2(1.5, 0.5) * SCREEN_PIXEL_SIZE;
	vec3 seen = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 contrast = max(abs(seen - textureLod(screen_texture, SCREEN_UV + offset, 0.0).rgb),
		abs(seen - textureLod(screen_texture, SCREEN_UV - offset, 0.0).rgb));
	offset = vec2(-0.5, 1.5) * SCREEN_PIXEL_SIZE;
	contrast = max(contrast, max(abs(seen - textureLod(screen_texture, SCREEN_UV + offset, 0.0).rgb),
		abs(seen - textureLod(screen_texture, SCREEN_UV - offset, 0.0).rgb)));
	vec3 weights = vec3(0.28, 0.55, 0.17);
	float ink = smoothstep(0.012, 0.065, dot(contrast, weights));
	// Clear centre, darker rim against pale panels, shared upper-left light.
	float glint = 1.0 - smoothstep(0.10, 0.56 + 0.4 * edge, length(q + vec2(0.28)));
	float lip = smoothstep(0.27, 0.82, r);
	vec3 tint = COLOR.rgb * (1.0 - 0.46 * dot(seen, weights));
	float density = mix(0.23 + 0.65 * lip, 1.0, glint);
	if (pendant) {
		// The solid bead focuses a small crescent opposite the key light.
		float arc = abs(length(q + vec2(0.08, 0.15)) - 0.81);
		float focus = (1.0 - smoothstep(0.05, 0.22 + edge, arc)) * smoothstep(0.1, 0.64, dot(q, vec2(0.47, 0.88)));
		glint = max(1.0 - smoothstep(0.08, 0.34 + 0.36 * edge, length(q + vec2(0.28, 0.33))), 0.82 * focus);
		tint *= 0.56 + 0.41 * smoothstep(-0.62, 0.72, q.y);
		density = mix(0.40 + 0.30 * lip, 1.0, glint);
	}
	COLOR.rgb = mix(tint, vec3(1.0), glint / density);
	COLOR.a *= opacity * density * (1.0 - ink) * 0.90;
}
