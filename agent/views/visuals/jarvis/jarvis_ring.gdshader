shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

#include "jarvis_field.gdshaderinc"

uniform int style;
uniform float speed;
uniform float history[64];
uniform float history_head;
varying float depth;
varying float offset_px;

void vertex() {
	float start = style == 2 ? 0.08 : 0.22;
	float unfold = smoothstep(start, start + 0.72, deployment);
	VERTEX *= max(0.01, unfold);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 tangent = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(-VERTEX.y, VERTEX.x, 0.0, 0.0);
	vec2 dir = (tangent.xy * clip.w - clip.xy * tangent.w) * VIEWPORT_SIZE;
	vec2 normal = normalize(vec2(dir.y, -dir.x));
	float dpi = max(0.72, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 850.0);
	offset_px = UV.y * (style == 0 ? 40.0 : 7.0);
	clip.xy += normal * offset_px * dpi * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
	depth = (MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

float stroke(float y, float width, float aa) {
	return 1.0 - smoothstep(max(0.0, width - aa), width + aa, abs(y));
}

float angular_cut(float a, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(fract(a + 0.5) - 0.5));
}

void fragment() {
	float u = UV.x;
	float a = u + motion.y * speed;
	float y = offset_px;
	float aa = max(0.25, 0.52 * fwidth(y));
	float du = max(fwidth(a), 0.00001);
	float facing = smoothstep(-0.6, 0.65, depth);
	float shine = 0.5 + 0.5 * sin(TAU * (a * 3.0 + 0.11 * motion.x));
	vec3 color = mix(secondary.rgb, primary.rgb, 0.25 + 0.63 * shine);
	float alpha;
	if (style == 0) {
		float segment = angular_cut(a * 8.0, 0.42, du * 8.0);
		float fine = angular_cut(a * 240.0, 0.078, du * 120.0);
		float major = angular_cut(a * 24.0, 0.015, du * 12.0);
		float dial = stroke(y, 0.63, aa) * (0.34 + 0.55 * shine) * segment;
		float ticks = fine * stroke(y - 4.2, 2.0, aa) * 0.58 + major * stroke(y - 6.0, 4.5, aa) * 0.92;
		float rim = stroke(y + 4.8, 1.75, aa) * angular_cut(a * 4.0 + 0.14, 0.134, du * 4.0);
		float inner = stroke(y + 9.0, 0.48, aa) * angular_cut((u - 0.025 * motion.x) * 6.0, 0.3, du * 6.0);
		float arc = angular_cut((u - 0.012 * motion.y) * 4.0, 0.25, du * 4.0);
		float slots = angular_cut(u * 192.0 + 0.08 * y - 2.3 * motion.y, 0.28, du * 96.0);
		float tape = stroke(y + 15.2, 2.55, aa) * arc * slots;
		float sweep = exp2(-12.0 * fract((u - motion.y * 0.088) * 3.0));
		float scan = stroke(y - 12.7, 0.9, aa) * sweep;
		float marker = angular_cut(a * 8.0, 0.018, du * 4.0) * stroke(y - 13.1, 1.6, aa);
		// A moving read head decouples the sampling clock from the tick marks.
		float slot = fract(2.0 * u - 0.356) * 144.0;
		float bin = floor(slot);
		float index = mod(history_head - bin, 64.0);
		int previous = int(index) % 64;
		float value = mix(history[previous], history[(previous + 1) % 64], fract(index));
		float envelope = smoothstep(0.0, 3.0, bin) * (1.0 - smoothstep(52.0, 63.0, bin));
		float room = smoothstep(370.0, 590.0, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y));
		float h = (1.2 + value * 14.0) * envelope * room;
		float bars = angular_cut(slot - 0.5, 0.245, du * 144.0) * stroke(y + 20.0 + h * 0.5, h * 0.5, aa);
		bars *= min(1.0, 5.0 * value) * envelope * room;
		float cap = bars * smoothstep(18.1 + h, 20.0 + h, -y);
		alpha = dial + ticks * (0.53 + shine * 0.46) + rim * (0.48 + 0.47 * shine) + inner * 0.44;
		alpha += tape * (0.26 + 0.36 * shine) + scan + marker + bars * 0.88;
		color = mix(color, signal_color.rgb, min(1.0, major * step(1.0, y) + marker));
		color = mix(color, signal_color.rgb, cap);
	} else {
		float gyro = float(style == 2);
		float segment = angular_cut(a * 3.0, 0.39, du * 3.0);
		float orbit = stroke(y, 0.74 + 0.55 * gyro, aa);
		float twin = stroke(y - 3.0, 0.44, aa) * angular_cut(a * 5.0, 0.17, du * 5.0);
		float trail = fract(a * 2.0 * sign(speed));
		float tail = exp2(-7.0 * trail);
		float head = exp2(-sq(min(trail, 1.0 - trail) / (du * 4.6)) - sq(y / 2.35));
		alpha = orbit * (0.26 + segment * 0.38 + tail * 0.82) + twin * 0.46;
		alpha *= 0.5 + 0.5 * facing + 0.25 * gyro;
		alpha += 1.45 * head + 0.36 * tail * exp2(-1.4 * abs(y));
		vec3 hot = speed > 0.0 ? signal_color.rgb : mix(primary.rgb, vec3(1.0), 0.75);
		color = mix(color, hot, min(1.0, tail + head));
	}
	ALBEDO = color;
	ALPHA = min(1.0, alpha) * (style == 2 ? smoothstep(0.45, 0.72, deployment) : smoothstep(0.39, 0.78, deployment));
}
