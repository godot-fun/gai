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
uniform vec4 joints[9];
uniform vec4 wakes[9];
uniform vec3 engage;
uniform vec4 arrest_cue;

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
		float t = max(0.0, time - 0.0004 - spin * spin * 0.179);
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
	} else if (id < 5888.0) {
		// The cone grazes the virtual camera. Perspective accelerates
		// each glint as it approaches, then throws it out of focus.
		float birth = 0.003 + 0.047 * seed * seed;
		float duration = 0.113 + 0.176 * height;
		float t = clamp((time - birth) / duration, 0.0, 1.0);
		float z = 1.0 / (1.09 - t);
		float sparkle = hash21(vec2(id, 61.49));
		float radius = (0.27 + 1.41 * spin) * z * (t + 0.039) * 2.73;
		angle = arc + polarity * (0.86 * t - 0.21 * t * t);
		vec2 axis = radial(angle);
		point = core + axis * radius;
		blur = smoothstep(2.68, 8.51, z);
		float size = 0.015 + 0.052 * sparkle * sparkle;
		width = size * (z * 0.83 + 0.32) * (1.0 + 1.9 * blur);
		streak = width + radius * 0.294 * (0.36 + height * 1.32);
		angle += polarity * (0.14 - 0.12 * t);
		light = 0.92 * smoothstep(0.06, 0.35, t) * (1.0 - smoothstep(0.78, 1.0, t));
		light *= (0.76 + 0.66 * sparkle) * (1.0 - blur * 0.52);
		cold = step(0.23, sin(arc * 3.0 + polarity * seed));
	} else if (id < 6272.0) {
		// Metal filings spiral into the closing ring. The same pieces
		// hang at the clasp and tumble towards the eye after ignition.
		float shard = hash21(vec2(id, 1.97));
		float settling = smoothstep(-0.414, -0.004, time);
		float birth = -0.321 + spin * 0.193;
		float travel = max(0.0, time - 0.004 - 0.044 * spin * spin);
		float run = travel / (0.096 + 0.156 * height);
		float z = 1.0 / max(0.071, 1.0 - run * (0.93 + 0.08 * seed));
		float r = 2.18 + 7.15 * sqrt(seed) + 4.81 * (1.0 - settling);
		float side = sin(arc * 3.0) > 0.0 ? 1.0 : -1.0;
		float axis = arc + bearing + side * (0.86 * settling + 0.337 * travel + time * 0.63);
		point += radial(axis) * (r + (1.71 + 2.21 * spin) * travel) * z;
		float tumble = time * (15.0 + 21.4 * height) + 7.21 * travel;
		tilt = cos(tumble * side + 25.71 * spin);
		float short_axis = 0.031 + 0.143 * pow(shard, 4.0);
		float flare = pow(max(0.0, cos(tumble + arc)), 13.0);
		blur = smoothstep(1.38, 3.61, z);
		angle = axis + (1.27 + 1.04 * spin + 0.78 * tilt) * side * (1.0 - smoothstep(0.0, 0.53, run));
		width = short_axis * z * (0.19 + 0.93 * abs(tilt) + blur);
		streak = short_axis * (1.53 + 2.24 * spin) * z + min(3.1, 1.11 * run * run * z);
		light = smoothstep(birth, birth + 0.136, time) * (1.0 - smoothstep(0.58, 1.01, run));
		light *= (0.42 + 0.39 * abs(tilt) + 0.68 * flare) * (1.0 - 0.65 * blur);
		light *= smoothstep(2.21, 4.72, r) * (0.47 + 0.53 * smoothstep(0.22, 0.67, abs(sin(axis))));
		float macro = smoothstep(-0.209, -0.121, time) * (1.0 - smoothstep(0.122, 0.463, engage.z));
		float return_sweep = smoothstep(0.0, 0.616, arrest_cue.y) * (1.0 - smoothstep(0.0, 0.102, arrest_cue.z));
		light *= (1.0 - macro) * (1.0 - return_sweep);
		cold = step(0.17, polarity * sin(axis - 0.28) + 0.47 * (spin - 0.5));
		foil = 2.0;
	} else if (id < 8000.0) {
		// The shoulder vents to either side of the steel taper. The
		// shavings coast to a near standstill before falling back in.
		float j = id - 6272.0;
		int column = int(floor(j / 192.0));
		float index = mod(j, 192.0);
		vec4 pair = joints[column];
		bool bolt = index < 128.0;
		vec2 src = bolt ? pair.zw : pair.xy;
		float len = max(0.001, length(src));
		vec2 axis = src / len;
		float azimuth = atan(axis.y, axis.x + 0.00001);
		cold = step(0.0, -polarity * axis.x + 0.236 * (spin - 0.5));
		if (bolt) {
			float side = mod(index, 2.0) * 2.0 - 1.0;
			vec2 port = src + side * vec2(-src.y, src.x) * 0.106;
			float age = max(0.0, arrest_cue.x - 0.027 * spin * spin);
			float fast = 1.0 - exp(-29.7 * age);
			float drift = fast + 0.051 * age;
			float extent = 0.083 + 0.916 * height * height;
			float range_m = extent * drift;
			float fall = smoothstep(0.007, 0.69 + 0.208 * spin, arrest_cue.y);
			angle = azimuth + side * (0.36 + 1.465 * seed);
			vec2 launch = port + radial(angle) * range_m;
			launch.y += 0.053 * drift * drift;
			point += radial(atan(launch.y, launch.x + 0.00001) + 0.643 * fall * polarity) * length(launch) * (1.0 - fall);
			width = (0.013 + 0.043 * pow(spin, 3.0)) * (1.0 - 0.372 * fall);
			streak = width * 1.52 + extent * (0.331 + 0.26 * height) * (1.0 - fast);
			streak += 0.38 * fall * (1.0 - fall);
			angle += (azimuth + PI - angle + polarity * 0.144) * smoothstep(0.008, 0.297, fall);
			light = smoothstep(0.0, 0.011, age) * (1.0 - smoothstep(0.849, 1.0, fall));
			light *= (2.151 - 0.937 * fast) * (1.0 - 0.546 * smoothstep(0.057, 0.366, age)) + 0.86 * fall;
		} else {
			float t = clamp((time - 0.003 - spin * 0.009) / 0.104, 0.0, 1.0);
			angle = azimuth + (seed - 0.5) * 0.51 + polarity * t * 0.093;
			float range_m = (0.18 + height * height) * 8.6;
			point += src + radial(angle) * t * range_m * (1.4 - 0.38 * t);
			width = (0.009 + pow(spin, 3.0) * 0.037) * 1.91;
			streak = width * 1.2 + range_m * (0.12 + 0.16 * height) * (1.0 - t);
			light = smoothstep(0.0, 0.099, t) * (1.0 - smoothstep(0.3, 1.0, t));
		}
	} else if (time > 0.009 && time < 0.087) {
		// The luminous rivets leave a short exposure behind the breaking
		// ring. A few grains of hot dust shear off either side of each.
		int index = INSTANCE_ID - 8000;
		int k = index % 48;
		vec4 arc_path = wakes[index / 48];
		vec2 path = arc_path.zw - arc_path.xy;
		float span = length(path);
		vec2 axis = path / max(0.0001, span);
		vec2 cross_axis = vec2(-axis.y, axis.x);
		float radius = length(arc_path.zw);
		float alive = smoothstep(0.009, 0.032, time) * (1.0 - smoothstep(0.063, 0.087, time));
		alive *= smoothstep(0.046, 0.5, span) * (1.0 - smoothstep(8.1, 15.7, radius));
		cold = step(0.0, -polarity * axis.x + 0.124 * (spin - 0.5));
		float z = clamp(radius * 0.296, 0.76, 2.47);
		angle = atan(path.y, path.x + 0.00001);
		if (k < 4) {
			width = (k == 0 ? 0.072 : 0.246) * z;
			streak = min(5.6, span * 1.36);
			light = alive * (k == 0 ? 1.89 : 0.5);
			if (k >= 2) {
				angle += (k == 2 ? PI * 0.5 : 0.0);
				width = (k == 2 ? 0.034 : 0.351) * z;
				streak = (k == 2 ? 0.592 : 0.408) * z;
				light = alive * (k == 2 ? 1.98 : 1.86);
				foil = 3.0;
			} else {
				point -= axis * streak * 0.493;
			}
			point += arc_path.zw;
		} else {
			float u = 0.058 + 0.85 * pow(height, 0.821);
			float spread = (spin - 0.5) * (0.318 + 0.503 * seed + 0.48 * (1.0 - u));
			point += arc_path.xy + path * u + cross_axis * spread * z;
			angle -= spread * 0.346;
			width = (0.009 + 0.038 * pow(seed, 5.0)) * z;
			streak = 0.057 + 0.376 * min(4.0, span) * seed;
			light = alive * (0.57 + 1.04 * seed);
		}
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
	if (foil > 2.5) {
		float r = length(p);
		hot = exp(-r * r * 8.54);
		alpha = 0.581 * exp(-4.07 * r) + 0.57 * hot;
	} else if (foil > 1.5) {
		// Two planes sharing a hammered fold catch the light in turn.
		float v = p.y + 0.23 * p.x;
		float outline = 1.0 - max(abs(v) + 0.59 * abs(p.x), abs(p.x) + 0.28 * v);
		float soft = 0.163 + 0.632 * blur;
		alpha = smoothstep(-soft, soft, outline);
		float glint = exp(-23.0 * abs(v)) + 0.42 * exp(-12.1 * abs(outline));
		hot = min(1.0, glint + 0.51 * max(0.0, tilt * sign(v)) + 0.389 * blur);
		alpha *= 0.54 + 0.46 * smoothstep(-0.13, 0.12, v * sign(tilt));
	} else if (foil > 0.5) {
		float edge = 1.0 - abs(p.y) - 0.91 * abs(p.x);
		alpha = smoothstep(-0.18, 0.15, edge);
		hot = 0.53 * smoothstep(0.11, 0.94, sign(p.y) * tilt);
	}
	vec3 pigment = mix(dye, vec3(1.0, 0.993, 0.837), hot);
	COLOR = vec4(pigment, COLOR.a * light * alpha);
}
