shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D image : filter_linear, repeat_disable;
uniform bool prefilter;

vec3 emission(vec2 uv) {
	vec3 color = texture(image, uv).rgb;
	float peak = max(color.r, max(color.g, color.b));
	// Separate specular highlights from the blue shadows before blurring.
	float luma = dot(color, vec3(0.21, 0.71, 0.08));
	float gain = smoothstep(0.39, 1.09, peak) * (0.41 + 1.09 * luma);
	return color * gain;
}

void fragment() {
	vec2 pixels = vec2(textureSize(image, 0));
	vec2 step_px = 1.0 / pixels;
	vec3 sum;
	if (prefilter) {
		vec2 uv = (UV - 0.5) * (min(pixels.x, pixels.y) / pixels) + 0.5;
		vec2 d = step_px * 0.58;
		sum = emission(uv + d) + emission(uv - d);
		sum += emission(uv + vec2(-d.x, d.y)) + emission(uv + vec2(d.x, -d.y));
		sum *= 0.25;
	} else {
		// The 3x3 tent filter gathers neighboring pixels as well as the center
		// so single-pixel lights retain a smooth footprint when they move.
		vec2 x = vec2(step_px.x * 1.42, 0.0);
		vec2 y = vec2(0.0, step_px.y * 1.42);
		sum = texture(image, UV).rgb * 4.0;
		sum += (texture(image, UV + x).rgb + texture(image, UV - x).rgb) * 2.0;
		sum += (texture(image, UV + y).rgb + texture(image, UV - y).rgb) * 2.0;
		sum += texture(image, UV + x + y).rgb + texture(image, UV + x - y).rgb;
		sum += texture(image, UV - x + y).rgb + texture(image, UV - x - y).rgb;
		sum *= 0.0625;
	}
	COLOR = vec4(sum, 1.0);
}
