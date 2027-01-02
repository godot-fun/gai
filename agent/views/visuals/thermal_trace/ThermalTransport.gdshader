shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D deposits : repeat_disable, filter_linear;
uniform float seconds;
uniform float dt;
uniform float cooling = 1.0;

// Curling eddies at two scales, with upward drift strongest in hot air.
vec2 convection(vec2 p, float time) {
	vec2 a = p * 19.0 + vec2(time * 1.03, time * 1.78);
	vec2 b = p * 55.0 + vec2(-time * 1.4, time * 1.9) + 0.9 * sin(a.yx);
	return vec2(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y))
		+ vec2(sin(b.x) * cos(b.y), -cos(b.x) * sin(b.y)) * 0.52;
}

vec4 diffuse(vec2 uv, vec2 radius) {
	vec2 diagonal = vec2(radius.x, -radius.y);
	return (texture(deposits, uv - radius) + texture(deposits, uv + radius)
		+ texture(deposits, uv + diagonal) + texture(deposits, uv - diagonal)) * 0.25;
}

void fragment() {
	vec2 extent = vec2(textureSize(deposits, 0));
	vec2 cell = 1.0 / extent;
	vec2 metric = vec2(extent.y / extent.x, 1.0);
	vec4 center = texture(deposits, UV);
	vec2 wind = convection(UV / metric, seconds) * 0.073;
	wind.y -= 0.043 + 0.071 * center.b;
	vec2 drift = wind * dt * metric;
	// The surface retains the shape of the source. The warmer air above it
	// spreads further and lingers when the next glyph has already appeared.
	vec2 core_uv = UV - drift * 0.10;
	vec2 air_uv = UV - drift;
	float core = mix(texture(deposits, core_uv).r, diffuse(core_uv, cell).r, 1.0 - exp(-16.0 * dt));
	vec4 wide = diffuse(air_uv, cell * 1.26);
	float air = mix(texture(deposits, air_uv).b, wide.b, 1.0 - exp(-19.0 * dt));
	// Horizontal half of a separable Gaussian. Radiance completes the vertical half.
	vec2 x = vec2(cell.x, 0.0);
	float ink_mask = 0.228 * center.a
		+ 0.316 * (texture(deposits, UV - x * 1.385).a + texture(deposits, UV + x * 1.385).a)
		+ 0.070 * (texture(deposits, UV - x * 3.23).a + texture(deposits, UV + x * 3.23).a);
	COLOR = vec4(core * exp(-2.49 * dt * cooling), center.g, air * exp(-0.87 * dt * cooling), ink_mask);
}
