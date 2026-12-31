shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float time;
uniform float unit;
uniform float bearing;
uniform vec2 field;
uniform vec2 core;
uniform vec4 tips;
uniform bool daylight;
uniform float polarity;
uniform vec4 throats;
uniform vec2 jet;

varying flat vec3 dye;
varying flat float light;
varying flat float foil;
varying flat float tilt;
varying flat float blur;

vec2 radial(float a) {
	return vec2(cos(a), sin(a));
}

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash21(vec2(id, 7.31));
	float spin = hash21(vec2(id, 21.42));
	float height = hash21(vec2(id, 55.71));
	float arc = id * 2.399963;
	float streak = 0.0;
	float width = 0.0;
	float angle = 0.0;
	float cold = step(0.67, seed);
	vec2 point = core;
	light = 0.0;
	foil = 0.0;
	tilt = 0.0;
	blur = 0.0;
	if (id < 768.0) {
		// The stars fall inward in sheets as the two ends draw together.
		float life = 0.21 + 0.63 * height;
		float t = clamp((time + 1.16 - 0.89 * spin) / life, 0.0, 1.0);
		float r = 1.16 + (6.9 + 8.9 * seed) * (1.0 - t * t);
		angle = arc + 0.47 * t;
		point += radial(angle) * r;
		angle += PI - 0.221 * (1.0 - t);
		streak = 0.079 + (0.31 + 1.68 * spin) * t * t;
		width = 0.012 + 0.037 * height;
		light = smoothstep(0.0, 0.63, t) * (1.0 - smoothstep(0.77, 1.0, t));
		light *= 1.0 - smoothstep(-0.23, -0.039, time);
	} else if (id < 1536.0) {
		// The solder jets skim the tangent of the clasp in opposite directions.
		float t = max(0.0, time + 0.018 - spin * spin * 0.179);
		float drag = (1.0 - exp(-4.61 * t)) / 4.61;
		float side = mod(id, 2.0) * 2.0 - 1.0;
		angle = bearing + side * PI * 0.5 + 1.74 * (height - 0.5);
		vec2 base = mix(tips.xy, tips.zw, 0.5);
		point = base + radial(angle) * (5.32 + 28.1 * seed) * drag;
		point.y += 2.4 * t * t;
		width = 0.013 + 0.065 * spin;
		streak = (0.43 + 0.87 * seed) * exp(-8.8 * t) + 0.064;
		light = smoothstep(0.0, 0.022, t) * (1.0 - smoothstep(0.17, 0.41 + spin * 0.47, t));
		cold *= 0.21;
	} else if (id < 3072.0) {
		// A burst on a sphere. Forward streaks accelerate in projection.
		float t = max(0.0, time - 0.13 * spin * spin);
		float depth = 2.0 * height - 1.0;
		float radius = sqrt(max(0.01, 1.0 - depth * depth));
		float d = (3.82 + 13.17 * seed) * (1.0 - exp(-4.32 * t));
		float lens = 16.0 / max(3.1, 16.0 - d * depth);
		angle = arc - 0.16 * exp(-4.92 * t);
		float r = d * radius * lens;
		point += radial(angle) * r;
		width = (0.013 + 0.033 * spin) * lens;
		streak = min(3.27, (0.091 + 0.162 * d) * exp(-4.61 * t) * (0.41 + seed) * lens);
		light = smoothstep(0.0, 0.033, t) * smoothstep(0.7, 2.64, r);
		light *= 1.0 - smoothstep(0.09 + 0.28 * spin, 0.81 + height * 0.42, t);
		cold = step(0.26, sin(arc - 0.57) + (seed - 0.5));
	} else if (id < 4608.0) {
		// A thin hammered leaf tumbles about its long axis as it settles.
		float t = max(0.0, time - 0.074 - 0.36 * spin * spin);
		float q = 1.0 - exp(-3.72 * t);
		float d = (2.96 + 7.47 * seed) * q;
		float wind = 0.63 * q + 0.17 * t * sin(arc * 1.67);
		float size = 0.014 + 0.12 * pow(height, 7.0);
		tilt = cos(arc + (13.41 + 12.31 * seed) * t);
		point += radial(arc + wind) * (1.24 + d);
		point.y += (0.48 + 0.61 * spin) * t * t;
		angle = arc + time * (seed - 0.5) * 12.08 + 0.27 * tilt;
		width = size * (0.28 + 0.68 * abs(tilt));
		streak = size * (1.42 + 0.53 * seed);
		light = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.33, 0.67 + 1.31 * spin, t));
		light *= (0.56 + 0.44 * tilt * tilt) * smoothstep(1.61, 3.7, d);
		cold = step(0.87, seed);
		foil = 1.0;
	} else {
		// The cone grazes the virtual camera. Perspective accelerates
		// each glint as it approaches, then throws it out of focus.
		bool nose = id < 5632.0;
		bool moon = id >= 5120.0;
		float side = moon ? -1.0 : 1.0;
		float lag = side * polarity < 0.0 ? 0.352 : 0.0;
		float birth = nose ? -0.977 + lag + 0.219 * seed : 0.003 + 0.047 * seed * seed;
		float duration = nose ? (0.233 + 0.161 * height) : (0.113 + 0.176 * height);
		float t = clamp((time - birth) / duration, 0.0, 1.0);
		float z = 1.0 / (1.09 - t);
		float sparkle = hash21(vec2(id, 61.49));
		float radius = (0.27 + 1.41 * spin) * z * (t + 0.039) * (nose ? 1.0 : 2.73);
		angle = arc + (nose ? side : polarity) * (0.86 * t - 0.21 * t * t);
		vec2 axis = radial(angle);
		point = (nose ? (moon ? throats.zw : throats.xy) : core) + axis * radius;
		blur = smoothstep(2.68, 8.51, z);
		float size = 0.015 + 0.052 * sparkle * sparkle;
		width = size * (z * 0.83 + 0.32) * (1.0 + 1.9 * blur);
		streak = width + radius * (nose ? 0.172 : 0.294) * (0.36 + height * 1.32);
		angle += (nose ? side : polarity) * (0.14 - 0.12 * t);
		float under = smoothstep(-0.71, -0.11, axis.y);
		float power = nose ? (moon ? jet.y : jet.x) * (0.12 + 0.88 * under) : 0.92;
		light = power * smoothstep(0.06, 0.35, t) * (1.0 - smoothstep(0.78, 1.0, t));
		light *= (0.76 + 0.66 * sparkle) * (1.0 - blur * 0.52);
		cold = nose ? float(moon) : step(0.23, sin(arc * 3.0 + polarity * seed));
	}
	vec3 gold = mix(vec3(1.0, 0.372, 0.03), vec3(1.0, 0.959, 0.534), height);
	vec3 jade = mix(vec3(0.017, 0.684, 0.774), vec3(0.495, 1.0, 0.937), spin);
	dye = mix(gold, jade, cold);
	if (daylight) { dye *= vec3(0.79, 0.64, 0.54); }
	vec2 dir = radial(angle);
	float pixels = unit * width;
	light *= min(1.0, pixels / 1.53);
	vec2 local = dir * ((UV.x - 0.5) * streak * unit) + vec2(-dir.y, dir.x) * ((UV.y - 0.5) * max(2.0, pixels));
	VERTEX = (field * 0.5 + point) * unit + local * step(0.001, light);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float hot = 0.75 * smoothstep(0.54, 0.96, UV.x);
	float alpha = exp(-4.22 * abs(p.y)) * smoothstep(0.0, 0.92, UV.x);
	if (blur > 0.0) {
		float streak = (1.0 - smoothstep(0.25, 0.98, abs(p.y))) * (1.0 - smoothstep(0.1, 0.96, abs(p.x)));
		alpha = mix(alpha, streak, blur);
	}
	if (foil > 0.5) {
		float edge = 1.0 - abs(p.y) - 0.91 * abs(p.x);
		alpha = smoothstep(-0.18, 0.15, edge);
		hot = 0.53 * smoothstep(0.11, 0.94, sign(p.y) * tilt);
	}
	vec3 pigment = mix(dye, vec3(1.0, 0.993, 0.837), hot);
	COLOR = vec4(pigment, COLOR.a * light * alpha);
}
