shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// Living tissue grown from the catalyst field. The membrane is embossed from the catalyst
// gradient. In light mode the membrane draws a darker outline around the tissue.
uniform sampler2D field_tex : repeat_disable, filter_linear;
uniform float activity : hint_range(0.0, 1.0) = 0.0;
uniform float failure_tint : hint_range(0.0, 1.0) = 0.0;
uniform float coverage_gain : hint_range(0.0, 1.0) = 0.5;
uniform float glow_gain : hint_range(0.0, 1.0) = 1.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tissue_color : source_color = vec4(0.3, 0.7, 1.0, 1.0);
uniform vec4 membrane_color : source_color = vec4(0.7, 0.9, 1.0, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.35, 0.35, 1.0);

float catalyst(vec2 uv) {
	return texture(field_tex, uv).g;
}

void fragment() {
	float live = smoothstep(0.0, 0.02, activity);
	vec4 result = vec4(0.0);
	if (live > 0.001) {
		vec2 cell = vec2(1.0) / vec2(textureSize(field_tex, 0));
		float b = catalyst(SCREEN_UV);
		vec2 slope = vec2(catalyst(SCREEN_UV + vec2(cell.x, 0.0)) - catalyst(SCREEN_UV - vec2(cell.x, 0.0)),
			catalyst(SCREEN_UV + vec2(0.0, cell.y)) - catalyst(SCREEN_UV - vec2(0.0, cell.y)));
		float tissue = smoothstep(0.1, 0.3, b);
		float membrane = smoothstep(0.08, 0.16, b) - smoothstep(0.2, 0.32, b);
		float relief = clamp(dot(slope, vec2(-0.7, -0.7)) * 6.0, -1.0, 1.0);

		vec3 body = mix(tissue_color.rgb, error_color.rgb * 0.6 + vec3(0.25), failure_tint);
		vec3 rim = mix(membrane_color.rgb, vec3(0.92), failure_tint);
		float coverage = tissue * coverage_gain;
		if (light_mode > 0.5) {
			result = vec4(body * coverage, coverage);
			result = mix(result, vec4(0.0, 0.0, 0.0, 1.0), max(-relief, 0.0) * tissue * 0.22);
			result = mix(result, vec4(1.0), max(relief, 0.0) * tissue * 0.3);
			result = mix(result, vec4(body * 0.62, 1.0), membrane * glow_gain);
		} else {
			result = vec4(body * (0.78 + relief * 0.28) * coverage, coverage);
			result.rgb += rim * membrane * 0.36 * glow_gain;
		}
	}
	COLOR = result * (live * COLOR.a);
}
