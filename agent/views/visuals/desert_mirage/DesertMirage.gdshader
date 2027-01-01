shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"
uniform vec2 resolution;
uniform bool full_frame = false; // F6 only. The UI guard is always active.
uniform vec3 projection;
uniform sampler2D photograph : repeat_disable, filter_linear;

// White cards and pale code surfaces are only a few percent away from
// the light canvas. Keep their margins and spaces between glyphs quiet.
float clear_space(vec4 reading, vec2 uv) {
	float contrast = visual_peak(abs(reading.rgb - paper.rgb));
	float card = smoothstep(0.004, 0.021, contrast);
	float area = visual_peak(abs(reading.rgb - textureLod(ui, uv, 5.4).rgb));
	float text = smoothstep(0.016, 0.089, area);
	float tint = visual_peak(reading.rgb) - min(reading.r, min(reading.g, reading.b));
	float gain = light_theme ? mix(0.61,0.04,smoothstep(0.006,0.021,tint)) : 0.13;
	return (1.0 - reading.a)*(1.0 - gain*card)*(1.0 - 0.43*text);
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	float unit = projection.z;
	float pixel = 1.0 / unit;
	vec2 p = (UV*resolution - projection.xy)*vec2(1.0,-1.0)*pixel;
	vec3 scene = textureLod(photograph,UV,0.0).rgb;
	float wisp = cells(p*vec2(9.0,16.0) - vec2(0.67*clock.y,rise)).r - 0.5;
	float edge = smoothstep(0.012,0.35,UV.y)*(1.0 - smoothstep(0.84,1.0,UV.y));
	float reach = clock.z*0.951;
	vec2 reveal_scale = vec2(min(0.26,0.48*unit/resolution.x),unit/resolution.y);
	float distance_to_haze = length(p*reveal_scale) + 0.069*wisp;
	float open = smoothstep(0.0,0.22,reach - distance_to_haze);
	float coverage = clear_space(reading,SCREEN_UV)*(full_frame ? 1.0 : edge)*open;
	COLOR = vec4(scene, COLOR.a*coverage);
}
