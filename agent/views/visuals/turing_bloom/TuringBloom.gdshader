shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform sampler2D garden : repeat_disable, filter_linear;
uniform vec4 tissue_color : source_color;
uniform vec4 error_color : source_color;
uniform float activity;
uniform float failure_tint;
uniform float light_mode;
uniform vec2 ui_size;
uniform vec4 editor_bounds;
uniform vec4 button_bounds;

// Keep the whole hit target, including its focus ring, free of reflected light.
float control_clearance(vec2 point, vec4 bounds) {
	if (bounds.z <= 0.0) return 1.0;
	vec2 delta = max(vec2(0.0), abs(point - bounds.xy) - bounds.zw);
	return smoothstep(2.0, 32.0, length(delta));
}

// Preserve glyphs and their antialiasing while letting a curved petal cross
// the small difference in brightness between an empty card and its margin.
float clearance(vec2 uv) {
	vec4 base = protected_ui(uv);
	float ink = visual_peak(abs(base.rgb - paper.rgb));
	float edge = visual_peak(abs(base.rgb - textureLod(ui, uv, 2.0).rgb));
	float line = visual_peak(abs(base.rgb - textureLod(ui, uv, 3.4).rgb));
	float panel = visual_peak(abs(textureLod(ui, uv, 4.6).rgb - paper.rgb));
	float space = (1.0 - smoothstep(0.12, 0.193, ink)) * (1.0 - smoothstep(0.02, 0.079, edge));
	space *= 1.0 - 0.97 * smoothstep(0.019, 0.086, line);
	space *= 1.0 - 0.82 * smoothstep(0.054, 0.143, panel);
	return space * (0.96 - 0.21 * base.a);
}

void fragment() {
	vec4 flower = texture(garden, UV);
	float presence = smoothstep(0.0, 0.3, activity) * COLOR.a;
	vec3 tint = mix(tissue_color.rgb, error_color.rgb, failure_tint);
	flower.rgb += (light_mode < 0.5 ? tint * 0.04 : vec3(0.0)) * flower.a;
	vec2 point = UV * ui_size;
	float room = min(control_clearance(point, editor_bounds), control_clearance(point, button_bounds));
	COLOR = flower * (clearance(SCREEN_UV) * presence * room);
}
