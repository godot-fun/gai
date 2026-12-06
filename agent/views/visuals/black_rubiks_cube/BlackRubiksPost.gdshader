shader_type canvas_item;
render_mode unshaded;

uniform float bloom_strength : hint_range(0.0, 1.0) = 0.035;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.08;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.012;

float random_grain(vec2 point) {
	return fract(sin(dot(point, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// SubViewportContainer exposes its rendered viewport through the CanvasItem's own
	// TEXTURE. SCREEN_TEXTURE is the already-rendered parent canvas and is empty here when
	// the viewport background is transparent.
	vec2 uv = UV;
	vec2 center_vector = uv - vec2(0.5);
	vec4 base = texture(TEXTURE, uv);
	vec3 color = base.rgb;

	vec2 pixel = TEXTURE_PIXEL_SIZE * 2.0;
	vec3 blur = base.rgb * 0.40;
	blur += texture(TEXTURE, uv + vec2(pixel.x, 0.0)).rgb * 0.15;
	blur += texture(TEXTURE, uv - vec2(pixel.x, 0.0)).rgb * 0.15;
	blur += texture(TEXTURE, uv + vec2(0.0, pixel.y)).rgb * 0.15;
	blur += texture(TEXTURE, uv - vec2(0.0, pixel.y)).rgb * 0.15;
	float highlights = smoothstep(0.68, 1.0, max(blur.r, max(blur.g, blur.b)));
	color += blur * highlights * bloom_strength;

	float radius = length(center_vector * vec2(1.0, 0.88));
	color *= 1.0 - smoothstep(0.20, 0.72, radius) * vignette_strength;
	float grain = random_grain(FRAGCOORD.xy + vec2(TIME * 43.0, TIME * 17.0)) - 0.5;
	color += grain * grain_strength * base.a;

	// Never manufacture opacity outside the SubViewport. This keeps the effect composable
	// over the chat UI while retaining Spline's bloom/noise/chromatic treatment on the cube.
	COLOR = vec4(color, base.a);
}
