shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
instance uniform bool pinned = false;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"
#include "res://agent/views/sidebar/valley_wind.gdshaderinc"

float hill(float x, float center, float spread) {
	return 1.0 - smoothstep(0.0, spread, abs(x - center));
}

void fragment() {
	vec2 pixel = fwidth(UV);
	float width = pixel.y / pixel.x;
	float px = pixel.y;
	float hair = max(px, 0.024);
	// Snap the horizon to a pixel center at both odd and even header heights.
	float y = (floor(0.5 * round(1.0 / px)) + 0.5) * px - UV.y;
	float u = (1.0 - UV.x) * width;
	float x = (u - 0.14) / min(width, 4.6);
	float line = 1.0 - smoothstep(0.0, hair, abs(y));
	float alpha = line * mix(0.11, 0.34, smoothstep(0.0, 0.55, abs(UV.x - 0.58)));

	// Keep the peaks at the end of the rule. Let them recede on short headers.
	float fit = smoothstep(1.7, 4.0, width) * smoothstep(0.0, 0.20, UV.x);
	float t = pinned ? x : 0.88 - x;
	float far = 0.25 * hill(t, 0.376, 0.21) + 0.11 * hill(t, 0.56, 0.25);
	far *= 1.0 + 0.091 * sin(38.0 * t) + 0.039 * sin(81.0 * t);
	float near = 0.135 * hill(t, 0.26, 0.20) + 0.094 * hill(t, 0.49, 0.15);
	vec2 peaks = vec2(far, near) * fit;
	vec2 rim = smoothstep(vec2(0.0), vec2(0.048), peaks) * (1.0 - smoothstep(vec2(0.0), vec2(hair), abs(y - peaks)));
	float wash = (1.0 - smoothstep(-px, px, y - max(peaks.x, peaks.y))) * smoothstep(0.0, 0.21, y);
	float water = (1.0 - smoothstep(0.0, hair, abs(y + 0.50 * peaks.y + 0.035))) * smoothstep(0.0, 0.055, peaks.y);

	// Only the gilding moves. Reading fades it away with the light beside the list.
	float sun = 0.446 + 0.25 * sin(phase * 12.0 + (pinned ? 0.0 : 2.2));
	float light = edge_light_opacity * exp(-abs(x - sun) * 9.0);
	// Carry the reflection from the foothills toward the tip in each section.
	float sweep = wind_at((pinned ? 0.26 : 0.83) + 1.32 * clamp(1.0 - x, 0.0, 1.0));
	sweep *= sweep * (1.0 - smoothstep(0.78, 1.0, x));
	light += (1.0 - light) * sweep * fit;
	float tip = star(vec2(u - 0.14, y), 0.15);
	vec3 tint = mix(accent.rgb, mineral.rgb, 0.24);
	vec3 gold = night ? vec3(1.0, 0.84, 0.52) : vec3(0.82, 0.39, 0.06);
	vec3 color = mix(tint, gold, 0.37 * rim.x + 0.51 * light + 0.57 * tip);
	alpha += rim.x * (0.36 + light * 0.43) + rim.y * (0.39 + light * 0.22) + wash * 0.22 + water * 0.21;
	alpha += sweep * (0.15 * wash + 0.23 * water);
	alpha = max(alpha, (0.80 + 0.16 * sweep) * tip);
	COLOR = vec4(color, min(alpha, 0.94) * smoothstep(0.4, 1.0, width));
}
