shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/murmuration/MurmurationSilhouette.gdshaderinc"

// Row zero is the instantaneous position, followed by 32 fixed-time samples.
uniform vec4 path[33];
uniform float pressure[33];
uniform vec4 resolution;
uniform vec2 clock;
uniform bool ink;
uniform bool draft;
uniform vec4 plume_color : source_color;
uniform vec4 pearl_color : source_color;
uniform vec4 sun_color : source_color;

varying vec4 thread;
varying float phase;
varying flat float spread;
varying flat float mote;
varying flat vec3 stroke;

vec2 point_at(int i, float side) {
	vec4 pair = path[clamp(i, 0, 32)];
	return mix(pair.xy, pair.zw, side) * resolution.xy;
}

vec3 seed(float i) {
	vec3 p = fract(vec3(i) * vec3(0.1051, 0.1337, 0.1099));
	p += dot(p, p.yzx + 15.41);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// Reconstruct where each fleck was shed. Its motion starts at the tip, then
// the two counter-rotating vortices stretch and disperse the trail.
vec2 drift(float i, float side, vec2 corner, out vec4 shade, out vec3 shape) {
	shape = vec3(0.0);
	vec3 noise = seed(i + side * 971.0);
	bool flying = draft && i > 0.5 && int(i) % 7 == 0;
	float speed = flying ? 0.87 + 0.39 * noise.y : 1.5 + 0.084 * noise.y;
	float age = i < 0.5 ? 0.0 : fract(clock.x * speed + noise.x);
	float f = clamp(age * 31.0 + 1.0 - clock.y, 0.0, 31.999);
	if (age * 31.0 < clock.y) {
		f = age * 31.0 / max(0.0001, clock.y);
	}
	int k = int(f);
	vec2 a = point_at(k, side);
	vec2 b = point_at(k + 1, side);
	// A continuous tangent avoids a jump in the flight direction on each
	// sampling boundary, especially when the pointer changes course rapidly.
	float t = fract(f);
	vec2 before = point_at(k - 1, side);
	vec2 after = point_at(k + 2, side);
	vec2 d1 = 0.5 * (b - before);
	vec2 d2 = before - 2.5 * a + 2.0 * b - 0.5 * after;
	vec2 d3 = 1.5 * (a - b) + 0.5 * (after - before);
	vec2 center = a + t * (d1 + t * (d2 + t * d3));
	vec2 direction = -d1 - t * (2.0 * d2 + t * 3.0 * d3);
	float distance_px = length(direction);
	direction /= max(1.0, length(direction));
	vec2 across = vec2(direction.y, -direction.x);
	float strength = mix(pressure[k], pressure[k + 1], t);
	float spin = 13.0 * age - 3.91 * clock.x + 1.56 * side + noise.y * TAU;
	float radius = (0.011 + 0.094 * noise.z * noise.z) * age;
	float twist = (side * 2.0 - 1.0) * (0.042 * age - 0.141 * smoothstep(0.0, 0.94, age));
	vec2 offset = across * (twist + radius * sin(spin)) + direction * radius * cos(spin);
	float gleam = pow(0.5 + 0.5 * cos(1.26 * spin), 6.0);
	float size = max(0.96 / resolution.w, resolution.z * (0.00094 + 0.00174 * gleam + 0.0008 * noise.y));
	vec3 color = mix(plume_color.rgb, sun_color.rgb, 0.14 + 0.83 * noise.z);
	color = mix(color, pearl_color.rgb, 0.3 + 0.55 * gleam);
	float opacity = (0.59 + 0.49 * gleam) * pow(1.0 - age, 1.49) * smoothstep(0.0, 0.078, age);
	if (draft) {
		// The displaced air peels into two counter-rotating rolls. Stagger
		// release and follow the curve of the stroke at each bird's own age.
		float turn = (side * 2.0 - 1.0) * (0.53 + 0.42 * cos(9.1 * age + 0.77 * noise.y + 1.29 * clock.x));
		float radial = (0.031 + 0.10 * age) * (0.42 + 0.93 * noise.y) * smoothstep(0.0, 0.22, age);
		float roll = 12.1 * age + TAU * noise.x + 2.39 * side;
		offset = across * (turn + 0.42 * sin(roll)) * radial + direction * (0.54 * cos(roll) * radial - 0.009);
		color = mix(side < 0.5 ? plume_color.rgb : sun_color.rgb, pearl_color.rgb, 0.48 * gleam);
		opacity *= 0.48;
		if (flying) {
			float steer = turn * sin(6.72 * age + clock.x * 1.68) + 0.41 * sin(roll);
			vec2 heading = normalize(direction + across * steer + vec2(0.0001, 0.0));
			corner = corner.x * heading + corner.y * vec2(-heading.y, heading.x);
			size = max(2.1 / resolution.w, resolution.z * (0.0036 + 0.0091 * noise.z * noise.z));
			opacity *= (ink ? 2.71 : 3.89) * (0.44 + noise.y * 0.56);
			float beat = clock.x * (17.4 + 6.9 * noise.z) + noise.x * TAU;
			shape = vec3(0.64 + 0.27 * sin(beat), 0.79 / (size * resolution.w), 0.12 * cos(beat));
		}
		opacity *= smoothstep(0.01, 0.10, distance_px / resolution.z * 4.0);
	}
	if (i < 0.5) {
		size = resolution.z * 0.031;
		color = vec3(1.0, 0.89, 0.59);
		opacity = ink || draft ? 0.0 : 1.0;
	}
	shade = vec4(color, opacity * strength);
	return center + offset * resolution.z + corner * size;
}

void vertex() {
	mote = 0.0;
	stroke = vec3(0.0);
	if (VERTEX.y >= 17.5) {
		mote = VERTEX.x < 0.5 ? 2.0 : 1.0;
		phase = 0.0;
		spread = 0.0;
		vec4 shade;
		vec3 shape;
		VERTEX = drift(VERTEX.x, VERTEX.y - 18.0, UV, shade, shape);
		stroke = shape;
		if (shape.x > 0.0) {
			mote = 3.0;
		}
		thread = shade;
	} else {
		int row = int(round(VERTEX.x));
		int strand = int(round(VERTEX.y)) % 9;
		float serial = float(strand);
		float side = step(8.5, VERTEX.y);
		float age = max(0.0, (float(row) - 1.0 + clock.y) / 31.0);
		float alive = pressure[row];
		float scale = resolution.z;
		vec2 p = point_at(row, side);
		vec2 tangent = point_at(row - 1, side) - point_at(row + 1, side);
		tangent /= max(0.01, length(tangent));
		vec2 across = vec2(tangent.y, -tangent.x);
		float dir = 2.0 * side - 1.0;
		float seed = serial * 2.399963 + 1.56 * side;
		phase = age * 13.5 - clock.x * 4.11 + seed;
		// The wake widens and curls back towards the other wingtip.
		float billow = smoothstep(0.0, 0.94, age);
		float offset = dir * (0.055 * age - 0.146 * billow) + 0.035 * age * sin(4.0 * age + clock.x * 1.7 + seed);
		offset += 0.0052 * sin(phase) * smoothstep(0.0, 0.44, age);
		if (draft) {
			float opening = smoothstep(0.0, 0.27, age);
			float roll = 0.53 + 0.42 * cos(9.1 * age + 0.77 * serial / 8.0 + 1.29 * clock.x);
			offset = (0.024 + 0.14 * age) * opening * (dir * roll + 0.21 * sin(phase));
			alive *= 0.86 * opening;
		}
		p += across * offset * scale;
		spread = strand == 0 ? 1.0 : 0.0;
		float width = mix(max(0.93 / resolution.w, scale * 0.00137), scale * 0.011, spread);
		VERTEX = p + across * UV.x * width;
		vec3 color = mix(plume_color.rgb, pearl_color.rgb, 0.5 + 0.5 * cos(seed + sin(phase)));
		color = mix(color, sun_color.rgb, 0.64 * smoothstep(0.13, 0.77, age) + 0.31 * step(6.5, serial));
		float strength = alive * pow(max(0.0, 1.0 - age), 1.86);
		thread = vec4(color, strength * mix(0.52, 0.23, spread) * (ink ? 0.61 : 1.0));
	}
}

void fragment() {
	float x = abs(UV.x);
	float strand = (1.0 - smoothstep(0.0, 0.82, x)) * (0.65 + 0.35 * sin(phase * 1.34));
	float mist = exp(-3.72 * x * x);
	float profile = mix(strand, mist, spread);
	if (mote > 0.5) {
		float r = length(UV);
		profile = 1.0 - smoothstep(0.0, 0.88, r);
		if (mote > 2.5) {
			profile = silhouette(UV, vec4(stroke.xy, 0.41, 1.0), vec2(stroke.z, -stroke.z), ink);
		} else if (mote > 1.5) {
			float spike = exp(-42.0 * min(abs(UV.x), abs(UV.y))) * exp(-3.4 * r);
			profile = (1.0 - smoothstep(0.49, 1.0, r)) * (1.6 * exp(-9.0 * r) + 0.48 * spike);
		}
	}
	COLOR = vec4(thread.rgb, thread.a * min(1.0, profile));
}
