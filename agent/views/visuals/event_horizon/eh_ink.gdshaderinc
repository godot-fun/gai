// Three texels per glyph. Its source rectangle is in logical screen
// pixels. Its clock contains launch, duration, line seed and recovery phase.
// The third texel stores its position before the transcript moved.
uniform sampler2D ink_data : filter_nearest, repeat_disable;
uniform float u_ink_gain = 0.0;

float ink_age(vec4 clock) {
	return (u_glass.z - clock.x) / clock.y;
}

// The edge facing the hole unsticks before the far edge. The page only
// regains its strokes once the last fragment has crossed the horizon.
float ink_release(float age, vec2 local, vec4 cell, float heal) {
	vec2 ray = u_bh_uv * u_res - cell.xy - 0.5 * cell.zw;
	float edge = dot(local - 0.5, ray / max(1.0, length(ray)));
	return smoothstep(-0.032, 0.059, age + edge * 0.092)
			* (1.0 - smoothstep(heal, heal + 0.032, u_glass.z - edge * 0.012));
}

// Sample the leading above and below the baseline. Reject an outlying
// tap where a descender or an accent crosses the neighbouring margin.
vec3 ink_paper(sampler2D screen, vec2 origin, vec2 scale, vec4 cell) {
	vec2 lo = origin + (cell.xy + 0.5) * scale;
	vec2 hi = origin + (cell.xy + cell.zw - 0.5) * scale;
	vec3 a = textureLod(screen, mix(lo, hi, vec2(0.19, 0.0)), 0.0).rgb;
	vec3 b = textureLod(screen, mix(lo, hi, vec2(0.81, 0.0)), 0.0).rgb;
	vec3 c = textureLod(screen, mix(lo, hi, vec2(0.50, 1.0)), 0.0).rgb;
	return max(min(a, b), min(max(a, b), c));
}

float ink_contrast(vec3 type, vec3 paper) {
	vec3 d = abs(type - paper);
	return max(d.r, max(d.g, d.b));
}

vec3 ink_fire(float seed) {
	return mix(vec3(0.22, 0.72, 1.0), vec3(1.0, 0.42, 0.085), smoothstep(0.42, 0.61, seed));
}
