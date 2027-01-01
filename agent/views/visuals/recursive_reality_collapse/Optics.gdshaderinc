#include "../VisualBlend.gdshaderinc"

uniform vec2 extent;
uniform vec2 focus;
uniform float radius;
uniform float phase;
uniform vec4 motion; // energy, tool activity, error, closure
uniform vec2 wave; // travel, strength
uniform vec4 reading;
uniform bool night;
uniform vec4 aqua : source_color;
uniform vec4 indigo : source_color;
uniform vec4 amber : source_color;
uniform vec4 fault_color : source_color;

float sq(float x) {
	return x * x;
}

vec3 spectrum(float angle, float layer) {
	float turn = angle + 0.47 * layer - phase * 0.56;
	float blue = 0.5 + 0.5 * sin(turn * 2.0 + 0.38 * sin(turn * 3.0));
	float gold = pow(max(0.0, cos(turn + 0.73)), 7.0);
	vec3 tint = mix(aqua.rgb, indigo.rgb, blue);
	tint = mix(tint, amber.rgb, gold * (0.82 + 0.18 * motion.y));
	return mix(tint, fault_color.rgb, motion.z * (0.48 + 0.46 * blue));
}

float free_space(vec2 p, vec2 screen, vec4 base) {
	vec2 delta = max(vec2(0.0), max(reading.xy - p, p - reading.zw));
	float mouse = reading.z == 0.0 ? 1.0 : smoothstep(0.0, 86.0, length(delta));
	float contrast = visual_peak(abs(base.rgb - paper.rgb));
	float ink = smoothstep(0.105, 0.30, contrast);
	// Leave a dark (or paper-bright) gutter around thin strokes even
	// when the brightest part of a moving caustic passes behind them.
	float contrast_near = visual_peak(abs(base.rgb - textureLod(ui, screen, 2.65).rgb));
	float gutter = smoothstep(0.023, 0.102, contrast_near);
	float safe = (1.0 - ink) * (1.0 - 0.50 * base.a);
	return safe * mouse * (1.0 - 0.73 * gutter);
}

// The visible streaks and the chips flying through them use the same
// two logarithmic spirals, projected through the same tilted disc.
mat2 orbit_bank() {
	float tilt = -0.25 + 0.105 * cos(phase * 0.31);
	return mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt)));
}

vec2 orbit_span() {
	return vec2(mix(1.02, 1.55, smoothstep(0.8, 1.8, extent.x / extent.y)), 0.78);
}

float orbit_angle(float r) {
	return 1.13 - 1.48 * log(max(0.03, r)) + 0.39 * sin(phase * 0.53) + 1.76 * sq(motion.w);
}
