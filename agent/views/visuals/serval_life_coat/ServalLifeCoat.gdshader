shader_type canvas_item;
render_mode blend_mix, unshaded;

// Halftone pass of the Serval "LifeCoat". Ported verbatim from the cool-web-fx fragment shader:
// square dots on a 5 px grid, one life-cell sample per dot, a diagonal sparkle wave that shrinks
// the dots as it sweeps past, and a four-stop colour ramp driven by the cell's luma.
// The source composites the dots over its own dark paper; this overlay mixes them over the live
// interface instead, so the ramp's first stop and its alpha come from the effect script.

uniform sampler2D life_tex : filter_nearest, repeat_disable;
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform float spacing = 5.0;
uniform float soft = 0.5;
uniform float elapsed = 0.0;
uniform vec4 unlit_color : source_color = vec4(0.106, 0.071, 0.212, 1.0);
uniform vec4 dim_color : source_color = vec4(0.188, 0.133, 0.318, 1.0);
uniform vec4 mid_color : source_color = vec4(0.439, 0.247, 0.863, 1.0);
uniform vec4 hot_color : source_color = vec4(0.765, 0.682, 1.0, 1.0);
uniform float unlit_alpha : hint_range(0.0, 1.0) = 0.18;
uniform float coat_alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec2 feather = vec2(0.14, 0.11);

const float CONTRAST = 1.6;
const float DOT_MIN = 0.37;
const float DOT_SIZE = 0.1;
const float SPARKLE_AMOUNT = 0.27;
const float SPARKLE_SPEED = 1.8;
const float SPARKLE_SCALE = 6.5;
const float SPARKLE_JITTER = 0.1;
const float SPARKLE_SOFTNESS = 0.3;

void fragment() {
	vec2 p = UV * resolution;
	// Nearest grid point, top-down like the site's uv.
	vec2 c = floor(p / spacing + 0.5) * spacing;
	vec2 uv = c / resolution;
	float luma = clamp(texture(life_tex, uv).r * CONTRAST, 0.0, 1.0);
	// sparkleGate: a diagonal sine wave that shrinks dots as it sweeps past.
	float jitter = fract(sin(c.x * 0.113 + c.y * 0.217) * 43758.5453);
	float wave = sin((uv.x + uv.y * 0.6) * SPARKLE_SCALE - elapsed * SPARKLE_SPEED + jitter * SPARKLE_JITTER * 6.2831853);
	float size = max(0.0, DOT_MIN + luma * DOT_SIZE - smoothstep(0.5 - SPARKLE_SOFTNESS, 0.5 + SPARKLE_SOFTNESS, wave) * SPARKLE_AMOUNT);
	float radius = size * spacing * 0.5;
	vec2 corner = abs(p - c);
	float coverage = 1.0 - smoothstep(radius - soft, radius + soft, max(corner.x, corner.y));
	// Four-stop ramp on luma, the source's customSmooth = 1 path.
	float t = luma * 3.0;
	vec3 col = mix(mix(mix(unlit_color.rgb, dim_color.rgb, clamp(t, 0.0, 1.0)), mid_color.rgb, clamp(t - 1.0, 0.0, 1.0)), hot_color.rgb, clamp(t - 2.0, 0.0, 1.0));
	// The unlit grid keeps the source's 9% brand dots; lit cells take the full ramp colour.
	float dot_alpha = mix(unlit_alpha, 1.0, clamp(t, 0.0, 1.0));
	// Intersected edge masks, the source's --life-mask-x / --life-mask-y gradients.
	float mask = smoothstep(0.0, max(feather.x, 0.001), UV.x) * smoothstep(0.0, max(feather.x, 0.001), 1.0 - UV.x)
		* smoothstep(0.0, max(feather.y, 0.001), UV.y) * smoothstep(0.0, max(feather.y, 0.001), 1.0 - UV.y);
	COLOR = vec4(col, clamp(coverage * dot_alpha * mask * coat_alpha, 0.0, 1.0));
}
