shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D distances : repeat_disable, filter_linear;
uniform sampler2D history : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float decay = -1.0;

void fragment() {
	vec2 dx = vec2(SCREEN_PIXEL_SIZE.x, 0.0) * 1.5;
	vec2 dy = vec2(0.0, SCREEN_PIXEL_SIZE.y) * 1.5;
	vec2 center = texture(distances, UV).rg;
	float ring = texture(distances, UV - dx).r + texture(distances, UV + dx).r
		+ texture(distances, UV - dy).r + texture(distances, UV + dy).r;
	float smoothed = mix(center.r, ring * 0.25, 0.46);

	// Smooth only distances. Blending region IDs would select unrelated paths.
	float charge = 0.0;
	float receding = 0.0;
	if (decay >= 0.0) {
		vec3 old = textureLod(history, SCREEN_UV, 0.0).rgb;
		float approach = (old.r - smoothed) * (255.0 / 4.0);
		receding = smoothstep(0.75, 4.0, -approach);
		// Scrolling moves nearby edges away at the same time as others arrive.
		// A new panel has no such retreat in its neighborhood.
		float motion = textureLod(history, SCREEN_UV, 5.0).a;
		charge = max(old.b - decay, smoothstep(1.0, 5.5, approach));
		charge *= 1.0 - smoothstep(0.02, 0.13, motion);
	}
	COLOR = vec4(smoothed, center.g, charge, receding);
}
