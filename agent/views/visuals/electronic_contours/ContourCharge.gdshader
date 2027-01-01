shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D distances : repeat_disable, filter_linear;
uniform sampler2D history : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float decay = -1.0;

void fragment() {
	vec2 dx = vec2(SCREEN_PIXEL_SIZE.x, 0.0) * 1.5;
	vec2 dy = vec2(0.0, SCREEN_PIXEL_SIZE.y) * 1.5;
	vec2 center = texture(distances, UV).rg;
	vec2 ring = texture(distances, UV - dx).rg + texture(distances, UV + dx).rg
		+ texture(distances, UV - dy).rg + texture(distances, UV + dy).rg;
	vec2 smoothed = mix(center, ring * 0.25, 0.46);

	// Keep distances and contrast current. Only the light from new edges persists.
	float charge = 0.0;
	float receding = 0.0;
	if (decay >= 0.0) {
		vec3 old = textureLod(history, SCREEN_UV, 0.0).rgb;
		float approach = (old.r - smoothed.r) * (255.0 / 4.0);
		receding = smoothstep(0.75, 4.0, -approach);
		// Scrolling moves nearby edges away at the same time as others arrive.
		// A new word in a blank space has no such retreat in its neighborhood.
		float motion = textureLod(history, SCREEN_UV, 5.0).a;
		charge = max(old.b - decay, smoothstep(1.0, 5.5, approach));
		charge *= 1.0 - smoothstep(0.02, 0.13, motion);
	}
	COLOR = vec4(smoothed, charge, receding);
}
