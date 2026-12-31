shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float age;
uniform float unit;
uniform vec2 field;
uniform vec2 gaze;
uniform bool daylight;

varying flat vec3 pigment;
varying flat float mode;
varying flat float strength;
varying float along;
varying float strand;

// The apparent depth comes from an even distribution of stars on a sphere.
// Integrate linear drag and gravity analytically so a trail can be evaluated
// at several instants without a simulation buffer or a frame-rate dependency.
vec2 flight(vec2 velocity, float t) {
	vec2 terminal = vec2(0.095, 1.58);
	return terminal * t + (velocity - terminal) * ((1.0 - exp(-2.92 * t)) / 2.92);
}

void vertex() {
	// Each burst owns 96 four-piece streamers, 96 hot tips, 31
	// launch embers and a soft flash at the origin of the shell.
	float shell = floor(float(INSTANCE_ID) / 512.0);
	float id = mod(float(INSTANCE_ID), 512.0);
	float level = floor(shell * 0.5);
	float side = mod(shell, 2.0) * 2.0 - 1.0;
	float entropy = hash21(vec2(82.4, shell));
	float delay = 0.126 * shell + 0.024 * sin(shell * 4.0);
	float rise = 0.54 + 0.096 * entropy;
	float time = age - delay;
	float t = max(0.0, time - rise);
	float tall = smoothstep(0.91, 1.41, field.y / field.x);
	vec2 offset = vec2(0.139, 0.246);
	float radius = 2.12;
	if (level == 1.0) {
		offset = vec2(0.074, 0.51);
		radius = 1.26;
	} else if (level == 2.0) {
		offset = vec2(0.247, 0.16);
		radius = 1.45;
	} else if (level == 3.0) {
		offset = vec2(0.149, 0.36);
		radius = 2.18;
	}
	offset.y += side * (0.026 + 0.019 * entropy);
	offset.y = mix(offset.y, 0.12 + 0.043 * level + 0.011 * side, tall);
	if (level == 1.0 || level == 3.0) {
		offset.y = mix(offset.y, 0.86 - 0.034 * level - 0.023 * side, tall);
	}
	offset.x += 0.092 * tall;
	radius *= min(1.0, min(field.y * 0.092, field.x * 0.061 + 0.12));
	vec2 centre = field * vec2((0.5 - offset.x) * side, offset.y - 0.5) + gaze * 0.11;
	float index = id < 384.0 ? floor(id * 0.25) : id - 384.0;
	float seed = hash21(vec2(index + 0.6, shell + 7.32));
	float spark = hash21(vec2(shell + 1.1, index * 7.47));
	float twinkle = sin(seed * 178.1 + t * (29.0 + spark * 22.0));
	float brightness = 0.69 + 0.31 * twinkle;
	float fade = (1.0 - smoothstep(0.41 + spark * 0.24, 0.84 + spark * 0.79, t));
	float alloy = 0.0;
	if (level == 1.0 || (level == 2.0 && side > 0.0)) { alloy = 1.0; }
	if (level == 3.0 && side < 0.0) { alloy = 2.0; }
	vec3 gold = daylight ? vec3(0.82, 0.23, 0.025) : vec3(1.0, 0.57, 0.116);
	vec3 jade = daylight ? vec3(0.03, 0.36, 0.32) : vec3(0.13, 0.96, 0.82);
	vec3 red = daylight ? vec3(0.68, 0.07, 0.06) : vec3(1.0, 0.21, 0.059);
	vec3 dye = alloy == 1.0 ? jade : (alloy == 2.0 ? red : gold);
	if (level == 0.0 && side > 0.0 && spark < 0.38) { dye = red; }
	vec3 tip = daylight ? mix(dye, red, 0.22) : mix(dye, vec3(1.0, 0.964, 0.71), 0.65 + seed * 0.28);
	along = 0.0;
	strand = 0.0;
	mode = 0.0;
	vec2 local = vec2(0.0);
	if (id < 480.0) {
		float z = (index + 0.5) / 48.0 - 1.0;
		float azimuth = index * 2.39996 + shell * 1.7 + 0.137 * seed;
		vec2 direction = vec2(cos(azimuth), sin(azimuth)) * sqrt(1.0 - z * z);
		vec2 v = direction * (radius * (2.56 + 0.61 * seed)) + vec2(0.0, -0.88);
		float mass = (0.58 + 0.42 * seed) * (0.86 + 0.14 * z);
		strength = smoothstep(0.0, 0.084, t) * fade * mass;
		if (id < 384.0) {
			float u = (mod(id, 4.0) + UV.x) * 0.25;
			float tail = (0.12 + 0.42 * spark) * (1.0 - smoothstep(0.41, 1.93, t));
			float at = t - min(t, tail) * u;
			vec2 fall = vec2(0.095, 1.58);
			vec2 tangent = fall + (v - fall) * exp(-2.92 * at);
			vec2 normal = vec2(-tangent.y, tangent.x) / max(0.001, length(tangent));
			float width = max(0.022 * unit, 1.55);
			local = flight(v, at) + normal * (UV.y * 2.0 - 1.0) * width / unit;
			along = u;
			strand = spark * 81.4 + at * (47.0 + seed * 124.0);
			strength *= 0.96 * (0.7 + 0.3 * brightness);
			pigment = mix(dye, tip, 0.28);
		} else {
			mode = 1.0;
			float size = max(0.179 * unit, 6.1) * (0.6 + 0.7 * seed);
			local = flight(v, t) + (UV - 0.5) * size / unit;
			pigment = tip;
			strength *= 0.65 + 0.91 * brightness;
		}
	} else if (id < 511.0) {
		mode = 1.0;
		vec2 base = vec2(field.x * 0.5 * side - side * (0.94 + 0.84 * level), field.y * 0.5 - 0.63);
		float lag = (id - 480.0) / 31.0;
		float u = clamp(time / rise - lag * 0.53, 0.0, 1.0);
		vec2 point = mix(base, centre, u * (1.65 - 0.65 * u));
		point.x += side * sin(PI * u) * 0.31 + (seed - 0.5) * lag * 0.41;
		float size = max(0.28 * unit, 9.0) * (1.0 - 0.69 * lag);
		local = point - centre + (UV - 0.5) * size / unit;
		pigment = mix(tip, dye, lag);
		strength = (1.0 - lag) * smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.97, 1.0, u)) * 1.49;
	} else {
		mode = 2.0;
		local = (UV - 0.5) * radius * (2.08 + 0.65 * t);
		pigment = mix(dye, tip, 0.26);
		strength = smoothstep(0.0, 0.033, t) * (1.0 - smoothstep(0.11, 0.93, t));
	}
	if (strength <= 0.0) { local = vec2(0.0); }
	VERTEX = (field * 0.5 + centre + local) * unit;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float opacity;
	vec3 color = pigment;
	if (mode == 0.0) {
		float cross_section = exp(-abs(p.y) * 4.7);
		float powder = 0.45 + 0.55 * smoothstep(-0.41, 0.85, sin(strand));
		opacity = cross_section * powder * (1.0 - smoothstep(0.0, 1.0, along));
	} else if (mode == 1.0) {
		float hot = 1.0 - smoothstep(0.03, 0.22, r);
		float flare = exp(-abs(p.x * p.y) * 74.0) * (1.0 - smoothstep(0.0, 0.69, r));
		opacity = hot + 0.32 * flare + 0.41 * exp(-4.01 * r);
		color += daylight ? vec3(0.047) : vec3(0.47, 0.40, 0.23) * hot;
	} else {
		opacity = (0.51 * exp(-4.71 * r) + 0.68 * exp(-23.0 * r)) * (1.0 - smoothstep(0.6, 1.0, r));
		if (daylight) { opacity *= 0.31; }
	}
	COLOR = vec4(color, COLOR.a * min(1.0, opacity * strength));
}
