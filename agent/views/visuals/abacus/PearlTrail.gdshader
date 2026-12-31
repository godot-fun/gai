shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform vec4 control_a;
uniform vec4 control_b;
uniform float progress;
uniform float phase;
uniform bool inward;
uniform bool daylight;
uniform bool jade;

void vertex() {
	vec2 a = control_a.xy;
	vec2 b = control_a.zw;
	vec2 c = control_b.xy;
	vec2 d = control_b.zw;
	float start = inward ? min(progress + 0.73, 1.0) : max(0.0, progress - 0.73);
	float u = mix(start, progress, UV.x);
	vec2 ab = mix(a, b, u);
	vec2 bc = mix(b, c, u);
	vec2 cd = mix(c, d, u);
	vec2 left = mix(ab, bc, u);
	vec2 right = mix(bc, cd, u);
	vec2 tangent = (right - left) / max(0.0001, length(right - left));
	VERTEX = mix(left, right, u) + vec2(-tangent.y, tangent.x) * (UV.y - 0.5) * 0.922;
}

void fragment() {
	float x = UV.x;
	float y = UV.y - 0.5;
	float u = inward ? 1.0 - progress : progress;
	float t = 19.0 * (x - u * 1.35) - phase * 4.42;
	float thin = max(0.014, fwidth(y));
	float width = (1.0 - x) * (0.19 + 0.047 * sin(t * 0.83));
	float mid = abs(y);
	float filaments = 0.0;
	for (int i = 0; i < 5; i++) {
		float h = float(i);
		float wave = width * sin(t * (0.49 + h * 0.04) + h * 2.41);
		float offset = abs(y - wave);
		filaments += (1.0 - smoothstep(0.0, thin, offset)) * (0.25 + 0.29 * x);
		filaments += exp(-offset * 65.0) * 0.18;
	}
	float streak = exp(-mid * 39.1) + 0.46 * exp(-mid * 11.7) + filaments;
	vec2 cell = vec2(x * 94.1 - phase * 14.9, y * 11.0);
	vec2 delta = fract(cell) - 0.5;
	vec2 id = floor(cell);
	float seed = hash21(id);
	delta.y += 0.72 * (0.5 - seed);
	float drops = 1.0 - smoothstep(0.0, 0.21, length(delta));
	drops *= smoothstep(0.42, 0.92, seed) * (1.0 - smoothstep(0.11, 0.5, mid));
	float glow = exp(-mid * 53.0) + drops * 0.9;
	vec3 dye = jade ? vec3(0.096, 0.937, 0.854) : vec3(1.0, 0.57, 0.081);
	if (daylight) { dye *= vec3(0.82, 0.57, 0.62); }
	vec3 ink = mix(dye, vec3(1.0, 0.98, 0.79), min(1.0, glow));
	float fade = smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.79, 1.0, u));
	float alpha = min(1.0, streak + drops) * smoothstep(0.0, 0.81, x) * fade;
	COLOR = vec4(ink, alpha * COLOR.a);
}
