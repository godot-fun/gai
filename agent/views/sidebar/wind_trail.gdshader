shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/valley_wind.gdshaderinc"

uniform bool night;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float phase;
uniform vec2 rect_size;
uniform float span = 1.0;
uniform float gutter = 1.0;
uniform float list_height;

void fragment() {
	// Only this narrow strip sits above the title veils. The moving strokes
	// cannot enter the text or scrollbar, and selections paint above them.
	float y = UV.y * rect_size.y;
	float height = (rect_size.y - y) / span;
	float run = wind_progress(y, rect_size.y, span);
	float gust = descending_wind(run);
	// Turn toward the sun or moon only over empty sky.
	float clear = smoothstep(0.0, 0.15 * span, y - list_height);
	float inset = (1.0 - UV.x) * rect_size.x / gutter;
	float turn = clamp((0.91 - height) / 0.36, 0.0, 1.0);
	float x = inset - (rect_size.x / gutter - 2.0) * turn * turn * turn * clear;

	// Offset the second fold so it curls behind the first, then falls away.
	float twist = 17.0 * run - 2.28 * wind_seconds + 5.0 * phase;
	float fold = 1.18 + 0.40 * sin(twist) + 0.10 * sin(1.72 * twist + 0.8);
	float other = 1.18 + 0.50 * sin(twist + 1.76);
	float d = abs(x - fold);
	float tip = gust * gust;
	float width = 0.051 + 0.089 * tip + 0.64 / gutter;
	float rim = 1.0 - smoothstep(0.0, width, d);
	float silk = 1.0 - smoothstep(0.0, 0.74 * width, abs(x - other));
	float mask = smoothstep(0.4, 0.69, inset) * (1.0 - smoothstep(1.54, 1.79, x));
	mask *= mix(smoothstep(0.20, 0.47, height), smoothstep(0.55, 0.72, height), clear);
	mask *= smoothstep(0.0, 2.0 * gutter, y);
	mask *= 1.0 - 0.28 * upper_list_weight(run);
	vec3 ink = mix(mineral.rgb, accent.rgb, 0.55);
	vec3 gold = night ? vec3(1.0, 0.91, 0.67) : vec3(0.78, 0.37, 0.10);
	float veil = exp(-d * 2.14);
	vec3 color = mix(ink, gold, 0.87 * rim);
	float strength = 0.24 * veil + 0.17 * silk + 0.29 * gust * rim;
	COLOR = vec4(color, mask * tip * strength);
}
