shader_type canvas_item;

uniform sampler2D desktop : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 bounds;
uniform float restore_chat;
uniform bool dark;
uniform float closing;
varying vec2 pixel;

void vertex() {
	pixel = VERTEX;
}

void fragment() {
	vec3 base = textureLod(desktop, SCREEN_UV, 0.0).rgb;
	// Protect colored syntax and icons as well as neutral glyphs.
	vec3 ink = dark ? base : 1.0 - base;
	float foreground = smoothstep(0.16, 0.41, max(ink.r, max(ink.g, ink.b)));
	float em = bounds.w;
	float chat = smoothstep(bounds.x - 2.0 * em, bounds.x, pixel.x);
	float toolbar = 1.0 - smoothstep(bounds.y, bounds.y + 0.75 * em, pixel.y);
	float input_area = chat * smoothstep(bounds.z - 0.75 * em, bounds.z, pixel.y);
	float restore = max(mix(restore_chat, 0.94, closing) * chat, max(toolbar, input_area));
	COLOR = vec4(base, mix(restore, 1.0, foreground));
}
