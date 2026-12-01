shader_type canvas_item;
render_mode unshaded;

// Keeps the SubViewport's alpha exactly as the blob rendered it and adds a little highlight
// bloom, so the chrome reads as metal instead of flat grey over the chat.
uniform float bloom_strength : hint_range(0.0, 1.0) = 0.16;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	// SubViewportContainer exposes its viewport through the CanvasItem's own TEXTURE; the
	// transparent background arrives as alpha, which must never be manufactured here.
	vec4 base = texture(TEXTURE, UV);
	vec2 pixel = TEXTURE_PIXEL_SIZE * 2.0;
	vec3 blur = base.rgb * 0.36;
	blur += texture(TEXTURE, UV + vec2(pixel.x, 0.0)).rgb * 0.16;
	blur += texture(TEXTURE, UV - vec2(pixel.x, 0.0)).rgb * 0.16;
	blur += texture(TEXTURE, UV + vec2(0.0, pixel.y)).rgb * 0.16;
	blur += texture(TEXTURE, UV - vec2(0.0, pixel.y)).rgb * 0.16;
	float highlights = smoothstep(bloom_threshold, 1.0, max(blur.r, max(blur.g, blur.b)));
	COLOR = vec4(base.rgb + blur * highlights * bloom_strength, base.a);
}
