#include "../VisualBlend.gdshaderinc"

uniform vec2 extent;
uniform vec2 focus;
uniform float radius;
uniform float phase;
uniform vec4 motion; // energy, tool activity, error, closure
uniform vec2 wave; // travel, strength
uniform vec4 stage; // lift, reveal, collapse front, intensity
uniform vec4 timing; // seconds since lift, travel, full field radius, graphics detail
uniform vec4 reading;
uniform vec4 editor;
uniform float quiet;
uniform vec4 captions[4]; // two pairs of center/age/opacity and axis/side/kind
uniform bool night;
uniform vec4 aqua : source_color;
uniform vec4 indigo : source_color;
uniform vec4 amber : source_color;
uniform vec4 fault_color : source_color;

float sq(float x) {
	return x * x;
}

float line(float d, float width) {
	return 1.0 - smoothstep(max(0.0, width - 0.67), width + 0.67, abs(d));
}

vec3 spectrum_at(float angle, float layer, float moment, float working, float writing) {
	float turn = angle + 0.47 * layer - moment * 0.56;
	float blue = 0.5 + 0.5 * sin(turn * 2.0 + 0.38 * sin(turn * 3.0));
	float gold = pow(max(0.0, cos(turn + 0.73)), 7.0);
	vec3 tint = mix(aqua.rgb, indigo.rgb, mix(blue, 0.71, 0.32 * (1.0 - writing) * (1.0 - working)));
	tint = mix(tint, amber.rgb, gold * (0.51 + 0.24 * writing + 0.24 * working + 0.25 * motion.w));
	return mix(tint, indigo.rgb, 0.36 * smoothstep(2.0, 11.0, layer));
}

vec3 spectrum(float angle, float layer) {
	return spectrum_at(angle, layer, phase, motion.y, 0.62);
}

float free_space(vec2 p, vec2 screen, vec4 base) {
	vec2 delta = max(vec2(0.0), max(reading.xy - p, p - reading.zw));
	float mouse = reading.z == 0.0 ? 1.0 : smoothstep(0.0, 86.0, length(delta));
	if (editor.z != 0.0) {
		vec2 box = max(vec2(0.0), max(editor.xy - p, p - editor.zw));
		mouse *= smoothstep(0.0, 52.0, length(box));
	}
	float contrast = visual_peak(abs(base.rgb - paper.rgb));
	float ink = smoothstep(0.105, 0.30, contrast);
	// Leave a dark (or paper-bright) gutter around thin strokes even
	// when the brightest part of a moving caustic passes behind them.
	float contrast_near = visual_peak(abs(base.rgb - textureLod(ui, screen, 2.65).rgb));
	float gutter = smoothstep(0.023, 0.102, contrast_near);
	float safe = (1.0 - ink) * (1.0 - 0.50 * base.a);
	return safe * mouse * (1.0 - 0.73 * gutter) * (1.0 - 0.78 * quiet);
}

// The gem forms inside the last few falling panes, before their outline
// gets any smaller than its girdle. Fragments share the same silhouette.
float brilliance(float c) {
	return smoothstep(0.267, 0.431, c);
}

float gem_radius(float c) {
	float span = min(extent.x, extent.y);
	float compression = smoothstep(0.644, 0.763, c);
	float size = span * (0.107 - 0.028 * smoothstep(0.411, 0.632, c));
	return size * brilliance(c) * (1.0 - pow(compression, 1.45));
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
	return 1.13 - 1.48 * log(max(0.03, r)) + 0.39 * sin(phase * 0.53) - 1.69 * smoothstep(0.115, 0.67, motion.w);
}
