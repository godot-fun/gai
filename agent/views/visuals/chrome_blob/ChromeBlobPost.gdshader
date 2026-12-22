shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D highlights : filter_linear, repeat_disable;
uniform sampler2D diffusion : filter_linear, repeat_disable;
uniform vec4 ink_color : source_color;
uniform bool light_mode;
uniform vec3 dial_light;
uniform float growth;
uniform float edge_blend = 0.0;
uniform float sensor_fraction = 1.0;
varying vec4 modulation;

void vertex() {
	modulation = COLOR;
}

// Four displaced taps plus the centre give each scale a soft shoulder.
vec4 spread(sampler2D layer, vec2 uv, vec2 step_uv) {
	vec2 a = vec2(step_uv.x, step_uv.y);
	vec2 b = vec2(step_uv.x, -step_uv.y);
	vec4 sides = texture(layer, uv + a) + texture(layer, uv - a)
		+ texture(layer, uv + b) + texture(layer, uv - b);
	return 0.32 * texture(layer, uv) + 0.17 * sides;
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	vec2 sensor_uv = 0.5 + p / sensor_fraction;
	// The transparent MSAA resolve already stores premultiplied colour.
	vec4 base = texture(TEXTURE, sensor_uv);
	vec4 result = base;
	if (r < 0.371) {
		vec2 texel = TEXTURE_PIXEL_SIZE;
		vec4 fine = spread(highlights, sensor_uv, 4.8 * texel);
		// Integrate the moving outline over a fraction of a pixel. Filter
		// premultiplied colour and coverage together, leaving solid areas alone.
		if (edge_blend > 0.0 && fine.a > 0.001 && fine.a < 0.999) {
			vec2 dx = vec2(1.5 * texel.x, 0.0);
			vec2 dy = vec2(0.0, 1.5 * texel.y);
			vec4 left = texture(TEXTURE, sensor_uv - dx);
			vec4 right = texture(TEXTURE, sensor_uv + dx);
			vec4 top = texture(TEXTURE, sensor_uv - dy);
			vec4 bottom = texture(TEXTURE, sensor_uv + dy);
			float edge = max(abs(left.a - right.a), abs(top.a - bottom.a));
			base = mix(base, 0.25 * (left + right + top + bottom), edge * edge_blend);
			result = base;
		}
		vec4 wide = spread(diffusion, sensor_uv - vec2(0.0, 0.004), 21.0 * texel);
		float mask = 1.0 - smoothstep(0.302, 0.371, r);
		vec3 tint = mix(vec3(0.28, 0.43, 0.92), ink_color.rgb, smoothstep(-0.17, 0.21, p.x));
		vec3 spill = fine.rgb * 0.155 + wide.rgb * 0.23 * mix(vec3(1.0), tint, 0.36);
		result.rgb += spill * (1.0 - base.rgb) * mask * (light_mode ? 0.72 : 1.0);

		// Use the filtered silhouette to anchor the chrome to the dial.
		float pool = (1.0 - smoothstep(0.16, 0.36, length(p - vec2(0.0, 0.022)))) * growth;
		vec3 wash = light_mode ? vec3(0.04, 0.12, 0.28) : tint;
		float ambient = light_mode ? 0.18 * pool + 0.37 * wide.a : 0.16 * pool + 0.11 * wide.a;
		float alpha = ambient * (1.0 - result.a) * mask;
		result += vec4(wash * alpha, alpha);
	}
	// The live typing cursor sits just outside the row of minute marks.
	float radius = 0.367;
	vec2 dir = dial_light.xy;
	float distance_to_head = length(p - dir * radius);
	float aa = TEXTURE_PIXEL_SIZE.x * sensor_fraction * 2.0;
	float point = 1.0 - smoothstep(0.003 - aa, 0.003 + aa, distance_to_head);
	float halo = exp2(-distance_to_head * distance_to_head * 7200.0);
	float trail = 1.0 - smoothstep(0.0, 0.0015 + aa, abs(r - radius));
	trail *= smoothstep(0.73, 1.0, dot(p, dir) / radius) * (1.0 - smoothstep(0.0, 0.001, dot(p, vec2(-dir.y, dir.x))));
	float penumbra = exp2(-distance_to_head * distance_to_head * 156.0);
	float lead = point + halo * (0.30 + 0.21 * dial_light.z) + trail * 0.84;
	lead = clamp(lead + penumbra * (0.028 + 0.068 * dial_light.z) * growth, 0.0, 1.0);
	result = mix(result, vec4(mix(ink_color.rgb, vec3(1.0), point * 0.56), 1.0), lead);
	// Honor VisualEffect's parent fade even at the brightest highlights.
	COLOR = vec4(result.rgb * modulation.rgb, result.a) * modulation.a;
}
