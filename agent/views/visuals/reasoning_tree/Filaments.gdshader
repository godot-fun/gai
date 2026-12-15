shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

varying float radius;
varying float arrival;
varying float depth;
varying vec2 surface;
varying float light;
// The vertex style matches Stroke in ReasoningTreeGeometry.gd.
const int BARK = 0;
const int SILK = 1;
const int TWIG = 2;
const int THREAD = 3;
const int PENDANT = 4;
const int WISP = 5;
const int SNOW = 6;
varying vec4 foliage_cycle;

varying flat int kind;
varying vec3 dye;
varying flat vec4 event;

// The streams start half a turn apart. Use the slope in the projected plane
// to keep the luminous core thin even as it crosses the front of the trunk.
vec3 helix(float t, float channel) {
	float a = 11.85 * t + PI * channel - seconds * 0.76 + 0.42 * sin(6.28 * t);
	float width = 131.0 - 55.0 * t;
	float x = (20.0 + 41.0 * sin(PI * t)) * cos(8.88 * t);
	return vec3(x + width * sin(a), 17.0 * cos(a) - t * 488.0, cos(a));
}

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	dye = COLOR.gba;
	radius = CUSTOM0.x;
	arrival = CUSTOM0.z;
	depth = CUSTOM0.y;
	int limb = int(CUSTOM0.w);
	event = limb < 0 ? vec4(-1.0) : calls[max(0, limb)];
	light = signal_at(arrival, event);
	foliage_cycle = seasons(season_delay(CUSTOM1.xy)) * (1.0 - smoothstep(0.0, 0.76, finish));
	if (growth < arrival + 0.123 && (kind == BARK || kind == SILK || kind == TWIG)) {
		float span = limb < 0 ? 0.121 : 0.072;
		float thicken = smoothstep(-0.008, span, growth - arrival);
		VERTEX = mix(CUSTOM1.xy, VERTEX, thicken);
		UV.x *= thicken;
		radius *= thicken;
	}
	if (kind == WISP) {
		vec3 path = helix(UV.y, dye.x);
		vec2 tangent = normalize(helix(UV.y + 0.001, dye.x).xy - path.xy);
		VERTEX = path.xy + vec2(-tangent.y, tangent.x) * UV.x;
		depth = path.z;
		dye.z *= smoothstep(-0.81, -0.36, depth) * smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.66, 1.0, UV.y));
	} else if (kind == SNOW) {
		float cover = smoothstep(0.16, 0.98, foliage_cycle.w) * smoothstep(0.06, 0.19, growth - arrival);
		VERTEX = mix(CUSTOM1.xy, VERTEX, cover);
		radius *= cover;
		UV.x *= cover;
		dye.z *= cover;
	} else if (kind == PENDANT) {
		VERTEX.x += swing(CUSTOM0.w) * UV.y;
	}
	VERTEX += breeze(VERTEX);
	surface = VERTEX;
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
		// Reconstruct the transverse axis of each winding ribbon in design units.
		// Cylindrical flutes reflect the moon and leave a cold translucent core.
		float x = clamp(UV.x / max(0.01, radius), -1.0, 1.0);
		float theta = asin(x);
		float braid = 6.0 * theta + phase * 1.43 + 1.6 * sin(theta * 2.4 + phase * 0.38);
		float cut = sin(braid) + 0.33 * sin(3.0 * braid + 0.41 * phase);
		vec2 across = normalize(dFdx(surface) * dFdx(UV.x) + dFdy(surface) * dFdy(UV.x) + vec2(0.00001));
		float normal = theta + 0.31 * cut * smoothstep(0.84, 6.1, radius);
		vec3 n = vec3(across * sin(normal), cos(normal));
		vec3 key = normalize(vec3(moon_center() - surface, 422.0));
		float side = max(0.0, dot(n, key));
		vec3 bisector = normalize(key + vec3(0.0, 0.0, 1.0));
		float specular = pow(max(0.0, dot(bisector, n)), 27.0);
		float rim = pow(abs(x), 3.8);
		float grain = 0.047 * sin(UV.x * 2.74 + 3.5 * sin(phase + theta));
		color = jade(0.054 + grain + 0.31 * side + 0.11 * cut + 0.155 * light);
		color = mix(color, gold(0.49 + 0.49 * side + 0.21 * light), 0.79 * rim);
		color = mix(color, jade(0.97), 0.44 * specular);
		ink *= 0.83 + 0.17 * rim;
	} else if (kind == SILK) {
		float glint = bell(11.0 * (fract(UV.y * 1.86 - seconds * (0.29 + dye.y * 0.25) + dye.y) - 0.5));
		float front = smoothstep(-0.31, 0.54, depth);
		float specular = bell((depth - 0.66) * 6.0);
		color = mix(color, gold(1.0), min(1.0, glint + light * 0.39 + 0.39 * specular));
		color = mix(jade(0.18), color, 0.58 + 0.42 * front);
		ink *= 0.90 + 0.14 * sin(phase + seconds * 1.2) + 0.24 * light + glint * 0.69;
		ink *= mix(0.18, 1.0, front) + 0.17 * glint;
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
		float energy = mix(activity.x, activity.y, dye.x);
		float phase_u = fract(UV.y * 1.37 - activity.w + dye.x * 0.48) - 0.5;
		float pulse = bell(phase_u * (phase_u > 0.0 ? 38.0 : 6.8));
		float bead = bell(phase_u * 82.0);
		float arc = 4.3 * sin(UV.y * 14.0 - seconds * 1.71 + dye.x);
		float pen = 0.36 + (0.94 * pulse + 1.4 * bead) * energy;
		float thread = 1.0 - smoothstep(max(0.0, pen - aa), pen + aa, from_center);
		float glimmer = 0.36 * bell((UV.x - arc) / aa) + 0.20 * bell((UV.x + arc * 0.63) / aa);
		float spill = bell(from_center / (2.4 + 3.2 * pulse));
		float value = 0.77 + 0.14 * depth + 0.23 * pulse;
		color = mix(jade(value), gold(value), dye.x);
		color = mix(color, gold(1.0), energy * (0.28 * pulse + 0.65 * bead));
		ink *= (0.24 + 0.55 * energy) * (thread + glimmer + spill * (0.24 + 0.68 * pulse) + bead * spill);
	} else if (kind == SNOW) {
		float top = 1.0 - smoothstep(-0.62, 0.84, UV.x / (radius + 0.01));
		float glint = pow(0.5 + 0.5 * sin(surface.x * 1.7 - surface.y * 3.3 + seconds), 18.0);
		vec3 ice = night ? vec3(0.29, 0.55, 0.77) : vec3(0.17, 0.36, 0.57);
		color = mix(ice, vec3(0.92, 0.99, 1.0), min(1.0, 0.91 * top + 0.55 * glint));
	} else if (kind == THREAD) {
		ink *= 0.86 + 0.14 * cos(UV.y * 32.0 - seconds * 3.0);
	}
	if (kind <= THREAD) {
		vec3 cold = mix(vec3(0.069, 0.19, 0.40), vec3(0.72, 0.96, 1.0), clamp(shine, 0.0, 1.0));
		color = mix(color, cold, foliage_cycle.w * (kind == TWIG ? 0.87 : 0.47));
		vec3 russet = color * vec3(1.08, 0.62, 0.48) + vec3(0.28, 0.034, 0.016);
		color = mix(color, russet, foliage_cycle.z * 0.63);
		color = mix(color, color.bgr * vec3(1.18, 0.62, 1.04) + vec3(0.12, 0.07, 0.17), foliage_cycle.x * 0.32);
	}
	if (growth < 1.32) {
		float tip = bell((growth - arrival - 0.036) * 19.0);
		color = mix(color, gold(0.99), 0.93 * tip);
		ink *= 1.0 + 0.59 * tip;
	}
	if (finish > 0.0) {
		float t = finish + 0.42 * arrival;
		color = mix(color, gold(0.96), 0.78 * smoothstep(0.54, 1.02, t));
		ink *= 1.0 - smoothstep(0.92, 1.39, t);
	}
	COLOR = vec4(color, clamp(ink, 0.0, 1.0));
}
