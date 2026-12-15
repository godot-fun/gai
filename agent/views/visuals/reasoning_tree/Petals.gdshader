shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

// The vertex style matches Motif in ReasoningTreeGeometry.gd.
const int LEAF = 0;
const int SPARK = 1;
const int HAZE = 2;
const int PETAL = 3;
const int BUD = 4;
const int MOTE = 5;
const int GEM = 6;
const int SHOWER = 7;
const int POLLEN = 8;
const int BEACON = 9;
const int DROP = 10;
const int TRAIL = 11;

uniform vec2 flights[12]; // signed launch time and target mark on the moon

varying flat int kind;
varying flat vec3 dye;
varying flat vec4 event;
varying flat float seed;
varying flat float opacity;
varying flat float light;

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	seed = COLOR.b;
	float tint = COLOR.g;
	float size = CUSTOM0.x;
	float angle = CUSTOM0.y;
	float birth = CUSTOM0.z;
	int limb = int(CUSTOM0.w);
	event = limb < 0 ? vec4(-1.0) : calls[max(0, limb)];
	float phase = seed * TAU;
	float age = seconds * (0.90 + seed * 0.67);
	float wave = sin(age + phase + VERTEX.x * 0.018);
	float open = smoothstep(0.0, 0.17, growth - birth);
	light = signal_at(birth, event);
	float draft = length(wind.zw) * influence(VERTEX);
	light += draft * 0.85;
	float warmth = smoothstep(0.68, 0.85, tint + activity.z * 0.11);
	if (finish > 0.0) {
		warmth = mix(warmth, 1.0, smoothstep(0.0, 0.44, finish - birth * 0.54));
	}
	// A successful branch keeps a warm edge after the pulse. Its buds open in
	// sequence. Failed branches shed a few vermilion petals instead.
	float bloom = event.x == 2.0 ? smoothstep(0.06, 0.74, event.z + seed * 0.17) : 0.0;
	warmth = mix(warmth, 1.0, 0.49 * bloom * smoothstep(0.27, 0.78, tint));
	float tone = 0.04 + 0.57 * seed + 0.36 * tint + 0.095 * wave + 0.26 * light + 0.07 * bloom;
	dye = mix(jade(tone), gold(tone), warmth);
	opacity = COLOR.a * open;
	vec2 point = VERTEX + breeze(VERTEX);
	vec2 extent = vec2(size);

	if (kind == LEAF || kind == PETAL || kind == SHOWER) {
		// The two faces of a leaf alternate in the wind. Foreshortening is strongest
		// on the loose petals, which also accelerate downward in the closing gust.
		angle += 0.32 * wave + draft * sin(phase + seconds * 4.0);
		extent *= open * (0.67 + activity.z * 0.26 + activity.y * 0.10 + bloom * 0.055);
		extent.y *= 0.12 + 0.42 * abs(sin(phase + seconds * 0.98 + point.x * 0.019));
		if (kind == PETAL) {
			float t = fract(seconds * (0.087 + seed * 0.13) + seed * 19.0 + VERTEX.x * 0.005);
			point += vec2(132.0 * t + 28.0 * sin(phase + t * 12.0), t * -point.y);
			angle += t * 9.6;
			opacity *= smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.89, 1.0, t));
			dye = event.x > 2.5 ? ember() : mix(dye, gold(0.96), 0.64);
		} else if (kind == SHOWER) {
			float t = max(0.0, finish - seed * 0.43 - birth * 0.24);
			opacity = smoothstep(0.0, 0.20, t);
			point += vec2((angle - PI) * 54.0 * t + 84.0 * t, (350.0 * t - 197.0) * t);
			opacity *= smoothstep(0.0, 20.0, -point.y);
			angle += 6.2 * t;
			dye = gold(0.75 + 0.25 * seed);
		}
	} else if (kind == BUD) {
		float opening = max(bloom, smoothstep(0.16, 0.78, finish));
		extent *= 0.90 + opening * 0.58;
		dye = mix(dye, gold(0.96), opening);
		opacity *= 0.84 + 0.16 * wave;
	} else if (kind == MOTE) {
		point += 0.85 * draft * vec2(point.y - wind.y, wind.x - point.x);
		point += vec2(21.0 * sin(age * 0.71 + angle), 30.0 * cos(phase + seconds * 0.58));
		opacity *= (0.15 + 0.84 * pow(0.5 + 0.5 * wave, 3.0)) * smoothstep(-12.0, 37.0, -point.y);
		angle = 0.0;
	} else if (kind == GEM) {
		float hanging = smoothstep(0.32, 0.51, event.y);
		float quiet = smoothstep(0.12, 1.47, event.z);
		point.x += swing(CUSTOM0.w);
		extent *= hanging * open * mix(1.10, 0.59, quiet);
		extent.x /= max(0.7, aspect_scale);
		opacity *= step(0.5, event.x) * hanging;
	} else if (kind == POLLEN) {
		float t = event.z;
		float radius = (1.0 - exp(-t * 3.8)) * (21.0 + 65.0 * seed);
		point += vec2(cos(angle), sin(angle)) * radius;
		point.y += 94.0 * t * t - 46.0 * t;
		point.x += swing(CUSTOM0.w) + 18.0 * t;
		dye = event.x > 2.5 ? ember() : gold(0.97);
		opacity *= smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.25, 0.92, t));
		extent *= opacity;
	} else if (kind == DROP) {
		float t = smoothstep(0.08, DROP_TIME, event.z);
		float fall = clamp((event.z - 0.08) / (DROP_TIME - 0.08), 0.0, 1.0);
		point.y *= 1.0 - fall * fall;
		point.x = mix(point.x + swing(CUSTOM0.w), event.w, t);
		extent *= vec2(0.60, 0.64 + 0.54 * t);
		opacity *= smoothstep(0.0, 0.14, t) * (1.0 - step(DROP_TIME, event.z));
		dye = event.x > 2.5 ? ember() : gold(1.0);
	} else if (kind == TRAIL) {
		// A retiring pendant releases a comet. All points follow the same curve,
		// delayed along its tail. The leading point lands as the inlay appears.
		vec2 flight = flights[max(0, limb)];
		float t = (seconds + 1.0 - abs(flight.x)) / FLIGHT_TIME - angle * 0.15;
		if (flight.x == 0.0 || t < 0.0 || t > 1.08) {
			extent = vec2(0.0);
		} else {
			bool outer = flight.y >= 60.0;
			float a = flight.y * TAU / (outer ? -60.0 : 60.0);
			vec2 target = MOON_CENTER + vec2(sin(a) / aspect_scale, -cos(a)) * (outer ? OUTER_RING : INNER_RING);
			point.x += swing(CUSTOM0.w);
			float u = smoothstep(0.0, 1.0, t);
			vec2 bend = (point + target) * 0.5 + vec2(184.0, 230.0);
			vec2 tangent = mix(bend - point, target - bend, u);
			point = mix(mix(point, bend, u), mix(bend, target, u), u);
			dye = flight.x < 0.0 ? ember() : gold(1.0 - 0.34 * angle);
			opacity *= (1.0 - smoothstep(0.98, 1.08, t)) * (angle == 0.0 ? 1.7 : 0.77);
			extent *= angle == 0.0 ? vec2(1.0) : vec2(1.65, 0.61);
			angle = angle == 0.0 ? 0.0 : atan(tangent.y, tangent.x);
		}
	} else if (kind == BEACON) {
		float twinkle = pow(0.5 + 0.5 * wave, 12.0);
		float peak = min(light, 1.0);
		opacity *= 0.52 * twinkle + 1.37 * peak * (0.4 + seed);
		extent *= 0.44 + 0.74 * peak + 0.23 * twinkle;
		dye = gold(0.97);
		angle = 0.0;
	} else if (kind == SPARK || kind == HAZE) {
		opacity *= 0.83 + 0.17 * wave;
	}
	VERTEX = point + mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (UV * extent);
}

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

float glint(vec2 p) {
	float d = length(p);
	return 0.62 * exp2(-d * d * 9.0) + exp2(-d * d * 102.0)
			+ 0.45 * exp2(-45.0 * min(abs(p.x), abs(p.y)) - d * 3.8);
}

vec4 flower(vec2 p) {
	float d = length(p);
	float a = atan(p.y, p.x + 0.0001);
	float aa = max(fwidth(d), 0.009);
	float running = float(event.x == 1.0);
	float failed = float(event.x == 3.0);
	float age = event.z;
	float opened = smoothstep(0.0, 0.34, age);
	vec3 tint = mix(gold(0.91), jade(1.0), running);
	tint = mix(tint, ember(), failed);
	float shape = glint(p * 1.15);
	if (running > 0.0) {
		float ring = line(d - 0.42, 0.009, aa);
		float arc = smoothstep(-0.9, 1.0, sin(a * 2.0 - seconds * 5.6));
		shape += ring * (0.2 + arc) + line(abs(p.x) + abs(p.y) * 0.6 - 0.18, 0.008, aa);
	} else if (failed > 0.0) {
		vec2 tear = vec2(p.x * 1.45, p.y - 0.16 * opened);
		shape += line(abs(tear.x) + abs(tear.y) - 0.44, 0.021, aa);
		shape += line(abs(tear.x) - abs(tear.y), 0.012, aa) * (1.0 - smoothstep(0.12, 0.22, length(tear)));
	} else {
		float petal = abs(cos(3.0 * a + 0.16 * sin(seconds + seed * TAU)));
		float edge = (0.14 + 0.35 * pow(petal, 1.65)) * opened;
		shape += (0.25 + 0.51 * petal) * (1.0 - smoothstep(edge - aa, edge + aa, d));
		shape += 0.57 * line(d - edge, 0.008, aa);
		shape += 0.47 * line(d - 0.63 * opened, 0.0, aa) * (1.0 - smoothstep(0.0, 0.93, petal));
		shape += 0.73 * (1.0 - opened) * line(d - 0.85 * opened, 0.012, aa);
		tint = mix(gold(0.63), gold(1.0), min(1.0, 0.7 * petal + exp2(-d * d * 37.0)));
	}
	return vec4(tint, min(1.0, shape));
}

void fragment() {
	vec2 p = UV;
	float d = length(p);
	vec4 paint = vec4(dye, 1.0);
	if (kind == LEAF || kind == PETAL || kind == SHOWER) {
		float midrib = p.y + 0.28 * (1.0 - p.x * p.x);
		float leaf = abs(midrib) + pow(abs(p.x), 1.47);
		float aa = max(0.035, fwidth(leaf) * 0.55);
		paint.a = (1.0 - smoothstep(0.92 - aa, 0.92 + aa, leaf)) * (0.82 + 0.18 * p.x);
		paint.rgb = mix(dye, jade(1.0), 0.14 * smoothstep(0.0, aa, midrib));
		paint.rgb = mix(paint.rgb, gold(1.0), min(0.9, 0.09 * line(midrib, 0.02, aa) + 0.27 * light));
	} else if (kind == HAZE) {
		paint.a = 0.38 * exp2(-d * d * 6.4);
	} else if (kind == GEM) {
		paint = flower(p);
	} else {
		float flash = pow(0.5 + 0.5 * sin(3.0 * seconds + seed * 91.0), 8.0);
		paint.a = glint(p) * (0.6 + 0.55 * flash + 0.32 * light);
		if (kind == BUD && (event.x == 2.0 || finish >= 0.0)) {
			float petal = 0.5 + 0.5 * cos(5.0 * atan(p.y, p.x + 0.001) + seed * TAU + seconds * 0.32);
			float open = smoothstep(0.04, 0.82, max(event.z, finish));
			float outline = (0.14 + 0.22 * petal) * open;
			paint.a += 0.68 * (1.0 - smoothstep(outline, outline + 0.06, d));
		} else if (kind == BEACON) {
			paint.a += 0.7 * exp2(-d * d * 39.0) + 0.47 * exp2(-d * d * 5.0);
		}
		paint.rgb = mix(dye, gold(1.0), 0.45 + 0.45 * flash);
		if (kind == TRAIL) {
			paint.rgb = dye;
		} else if ((kind == POLLEN || kind == DROP) && event.x > 2.5) {
			paint.rgb = ember();
		}
	}
	COLOR = vec4(paint.rgb, clamp(paint.a * opacity, 0.0, 1.0));
}
