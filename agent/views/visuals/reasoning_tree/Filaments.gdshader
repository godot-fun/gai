shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

varying float radius;
varying float arrival;
varying float light;
// The vertex style matches Stroke in ReasoningTreeGeometry.gd.
const int BARK = 0;
const int SILK = 1;
const int TWIG = 2;
const int THREAD = 3;
const int PENDANT = 4;
const int WISP = 5;

varying flat int kind;
varying vec3 dye;
varying flat vec4 event;

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	dye = COLOR.gba;
	radius = CUSTOM0.x;
	arrival = CUSTOM0.z;
	int limb = int(CUSTOM0.w);
	event = limb < 0 ? vec4(-1.0) : calls[max(0, limb)];
	light = signal_at(arrival, event);
	if ((kind == BARK || kind == SILK) && CUSTOM0.y > 0.0) {
		dye.z *= limb < 0 ? smoothstep(0.09, 0.57, UV.y) : smoothstep(0.01, 0.24, UV.y);
	}
	if (kind == WISP) {
		float phase = UV.y * 10.8 - seconds * 0.92 + 0.61 * sin(UV.y * 5.4) + dye.x * TAU;
		VERTEX.x += (114.0 - 49.0 * UV.y) * sin(phase);
		VERTEX.y += 15.0 * cos(phase);
		dye.z *= (0.55 + 0.44 * cos(phase)) * smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.61, 1.0, UV.y));
		dye.x = 1.0;
	} else if (kind == PENDANT) {
		VERTEX.x += swing(CUSTOM0.w) * UV.y;
	}
	VERTEX += breeze(VERTEX);
}

void fragment() {
	float from_center = abs(UV.x);
	float aa = max(0.55, 0.68 * fwidth(UV.x));
	float coverage = 1.0 - smoothstep(max(0.0, radius - aa), radius + aa, from_center);
	coverage *= min(1.0, radius / aa + 0.26);
	float edge = from_center / (radius + 0.01);
	float ink = dye.z * coverage * smoothstep(-0.012, 0.028, growth - arrival);
	float phase = dye.y * TAU + 11.0 * UV.y;
	float shine = 0.49 + 0.27 * sin(phase - seconds * 1.6) + 0.30 * light;
	vec3 color = mix(jade(shine), gold(shine), dye.x);
	if (kind == BARK) {
		// Hollow, fluted core. A warm edge catches the light behind the moving threads.
		float flute = sin(UV.x * 1.45 + 4.3 * sin(phase) - seconds * 0.46);
		color = mix(jade(0.20 + 0.17 * flute), gold(0.58 + light * 0.28), pow(clamp(edge, 0.0, 1.0), 6.0));
		ink *= 0.60 + 0.30 * edge;
	} else if (kind == SILK) {
		float glint = bell(11.0 * (fract(UV.y * 1.86 - seconds * (0.29 + dye.y * 0.25) + dye.y) - 0.5));
		color = mix(color, gold(1.0), min(1.0, glint + light * 0.59));
		ink *= 0.73 + 0.27 * sin(phase + seconds * 1.2) + 0.34 * light + glint * 0.82;
	} else if (kind == TWIG) {
		color = mix(color, gold(0.98), min(1.0, light * 0.7));
		ink *= 0.85 + light * 0.32;
	} else if (kind == PENDANT) {
		// A tool unwinds a pendant. Its pulse catches the thread before the bud opens.
		float t = UV.y;
		float fringe = smoothstep(0.21 + t * 0.16, 0.29 + t * 0.16, event.y);
		ink *= step(0.5, event.x) * fringe * smoothstep(0.02, 0.72, t);
		ink *= mix(0.62, 1.0, 1.0 - smoothstep(0.0, 2.0, event.z));
		color = event.x > 2.5 ? ember() : gold(0.80 + 0.20 * cos(17.0 * t - seconds * 3.0));
	} else if (kind == WISP) {
		color = gold(0.80 + 0.2 * cos(phase + seconds));
		ink += ink * 1.6 * bell(34.0 * (fract(UV.y - seconds * 0.39 + dye.y) - 0.5));
	} else if (kind == THREAD) {
		ink *= 0.86 + 0.14 * cos(UV.y * 32.0 - seconds * 3.0);
	}
	COLOR = vec4(color, clamp(ink, 0.0, 1.0));
}
