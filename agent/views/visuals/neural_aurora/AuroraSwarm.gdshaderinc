// Each butterfly banks independently. The slower two hindwings trail the
// forewings. A flower, a branch and a feather are different launch points.
vec2 swarm(float part, vec2 uv, out vec3 hue, out float power) {
	float insect = floor(part * 0.25);
	float side = mod(part, 2.0) * 2.0 - 1.0;
	float lower = floor(mod(part, 4.0) * 0.5);
	float u = uv.x;
	float v = uv.y;
	float seed = hash21(vec2(insect, 0.31 + act.z));
	float t = visit_time;
	float heading = mod(insect, 2.0) * 2.0 - 1.0;
	float delay = 0.11 * insect;
	float fly = smoothstep(delay, 2.8 + delay, t);
	float phase = insect * 2.39996 + heading * t * 0.77;
	float sway = sin(phase);
	float swing = cos(phase);
	float width = min(0.72, 0.417 * extent.x);
	vec2 start = vec2(heading * 0.22, -0.17);
	vec2 arc = vec2(width * swing, 0.367 * sway);
	float bank = 0.65 * swing;
	if (int(act.x) == TREE) {
		start = vec2(swing * width * 0.52, -0.35 + 0.12 * sway);
		float rise = -0.153 + 0.036 * insect + 0.069 * sway;
		arc = vec2(heading * width * (0.741 + 0.321 * swing), rise);
	} else if (int(act.x) == LOTUS) {
		start = arc * 0.489;
		arc *= 1.034;
		bank = 1.46 * swing;
	} else if (int(act.x) == PHOENIX) {
		start.y = 0.366;
		arc = vec2(width * heading * (0.73 + 0.27 * swing), 0.174 + 0.168 * sway);
	} else {
		start *= 1.0 + 0.37 * sway;
		arc = vec2(heading * width * (0.81 + 0.217 * swing), -0.336 + 0.084 * insect + 0.032 * sway);
	}
	vec2 flutter = vec2(0.034 * sin(t * 2.83 + insect), 0.034 * sin(t * 2.17 + insect * 4.1));
	vec2 pivot = mix(start, arc - origin, fly) + flutter;
	float beat = (8.43 + 2.51 * seed) * t - u * 0.54 - 0.59 * lower + 2.41 * insect;
	float lift = 0.47 + 0.817 * sin(beat);
	vec2 tip = lower < 0.5 ? vec2(1.0 - 0.61 * v, -0.79 + v * 0.819) : vec2(0.632 - 0.545 * v, 0.036 + v * 0.428);
	tip += sin(PI * v) * vec2(0.128 + 0.017 * lower, 0.124 + 0.317 * lower);
	tip.y += 0.26 * lower * exp(-abs(v - 0.662) * 17.2);
	tip *= 1.0 - (0.033 + 0.041 * lower) * abs(sin(PI * 6.0 * v));
	vec3 wing = vec3(tip * u, 0.0);
	wing.xz = turn(lift) * wing.xz;
	wing.x *= side;
	wing.xz = turn(0.28 * sin(phase)) * wing.xz;
	wing.yz = turn(0.31 * cos(t * 3.15 + seed * 7.4)) * wing.yz;
	float size = (0.051 + 0.027 * seed) * (0.33 + 0.67 * fly) * (0.88 + 0.21 * sway);
	vec3 day = mix(vec3(1.0, 0.231, 0.034), vec3(1.0, 0.829, 0.265), v);
	vec3 night = mix(vec3(0.113, 0.28, 1.0), vec3(0.052, 1.0, 0.801), u);
	hue = mix(day, night, mod(insect + floor(seed * 3.0), 2.0));
	power = (0.967 + 0.19 * sway) * smoothstep(delay, 0.58 + delay, t) * (0.57 + 0.38 * fly);
	return pivot + turn(bank + 0.19 * sin(beat)) * wing.xy * size;
}

vec3 swarm_light(vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = uv.y;
	float rib = sin(18.85 * v + 0.59 * sin(PI * u));
	float dots = length(vec2((u - 0.793) * 11.8, (abs(rib) - 1.0) * 1.49));
	float glow = 0.091 + 0.74 * thread(0.977 - u, 0.043) + 0.39 * thread(rib, 0.211);
	glow += 0.67 * thread(min(v, 1.0 - v), 0.049);
	glow += 0.21 * thread(0.57 + 0.09 * rib - u, 0.037);
	vec3 silk = mix(hue, vec3(1.0, 0.89, 0.62), 0.23 * u);
	return silk * glow + vec3(1.0, 0.85, 0.375) * (0.81 * thread(dots, 0.419) + 0.72 * exp(-u * 6.81));
}

// Thin bodies curve along the same school path. Differentiating that path at
// the head keeps the eyes forward even through a tight turn.
vec2 school_path(float k, float group, float seed, float t) {
	float a = (0.76 + group * 0.23) * t + group * PI + act.z * TAU - k * 0.094;
	float across = (seed - 0.5) * (0.71 + 0.29 * cos(2.1 * a + k * 1.91));
	float r = 1.0 + 0.24 * across + 0.092 * cos(4.0 * a + group + t);
	float width = min(0.656, 0.386 * extent.x);
	if (int(act.x) == MEDUSA) {
		vec2 wake = vec2(width * cos(a), 0.146 + 0.199 * sin(a + 0.173 * group) + 0.158 * across - 0.239 * group);
		wake.y += 0.093 * sin(4.75 * wake.x + 2.3 * group - t);
		return wake - origin;
	}
	if (int(act.x) == KOI) {
		a = -a;
	}
	return vec2(width * cos(a), 0.374 * sin(a)) * r - origin;
}

vec2 shoal(float part, vec2 uv, out vec3 hue, out float power) {
	float group = step(20.0, part);
	float k = mod(part, 20.0);
	float seed = hash21(vec2(k, 47.0 + group + act.z));
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float t = visit_time;
	float swim = t * 10.3 + part * 13.7 + seed * 16.92;
	float phase = t + 0.37 * seed + 0.052 * sin(1.74 * t + 3.81 * k);
	vec2 p = school_path(k, group, seed, phase);
	vec2 path = school_path(k, group, seed, phase + 0.012) - p;
	vec2 forward = path / max(0.00001, length(path));
	float size = (0.062 + seed * 0.059) * (1.0 - k * 0.0172);
	float width = 0.19 * sqrt(max(0.0, sin(PI * pow(u, 0.83)))) * (1.0 - u);
	width += 0.152 * smoothstep(0.731, 1.0, u);
	float stroke = 0.117 * u * u * sin(swim - 5.7 * u);
	float roll = 0.79 + 0.178 * sin(5.26 * t + seed * 8.0);
	vec2 local = vec2(0.42 - u + 0.21 * exp(-v * v * 3.3) * pow(u, 8.0), width * v * roll + stroke);
	vec3 blue = mix(vec3(0.033, 0.521, 1.0), vec3(0.098, 1.0, 0.774), seed);
	vec3 gold = mix(vec3(1.0, 0.232, 0.031), vec3(1.0, 0.82, 0.178), seed);
	hue = mix(blue, gold, group);
	power = (0.216 + 0.462 * seed) * smoothstep(0.0, 0.62, t - k * 0.041) * (0.86 + 0.14 * cos(swim * 0.37));
	return p + mat2(forward, vec2(-forward.y, forward.x)) * local * size;
}

vec3 shoal_light(vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = 2.0 * uv.y - 1.0;
	float spine = thread(v, 0.27);
	float rim = thread(abs(v) - 0.81, 0.13);
	float eye = length(vec2(8.63 * (u - 0.192), v + 0.24));
	float glint = thread(eye - 0.219, 0.128);
	float facets = 0.5 + 0.5 * sin(37.3 * u + 1.6 * v * v);
	float light = 0.198 + 0.395 * spine + 0.46 * rim + 0.194 * facets;
	return hue * light + vec3(1.0, 0.917, 0.748) * (0.88 * glint + 0.183 * spine);
}
