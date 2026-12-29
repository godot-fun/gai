shader_type canvas_item;
render_mode unshaded, blend_add;

#include "res://agent/views/visuals/sand_dunes/DuneField.gdshaderinc"
#include "res://agent/views/visuals/sand_dunes/DuneLens.gdshaderinc"
#include "res://agent/views/visuals/sand_dunes/WhaleMotion.gdshaderinc"

uniform sampler2D terrain : repeat_disable, filter_linear;
uniform vec2 atlas;
uniform float phase;
uniform float elapsed;
uniform vec2 pointer;
uniform float aspect;
uniform float rain_count;
varying vec3 tint;

vec2 beacon() {
	float y = unpack_height(textureLod(terrain, field_uv(TRAVELER_FOOT), 0.0).rg);
	vec2 tip = vec2(TRAVELER_FOOT.x, y) + STAFF_TIP * TRAVELER_SIZE / vec2(figure_scale(aspect), 1.0);
	vec3 eye = eye_position(pointer, elapsed);
	vec2 ray = (tip - eye.xy) / (TRAVELER_FOOT.y - eye.z);
	return vec2(0.5) + (ray - vec2(0.036, -0.104)) * vec2(1, -1) / (LENS * framing_size(aspect));
}

// Reconstruct the projected point on the animal at the instant it shed
// this grain. Later changes in pose cannot drag it along with the body.
vec2 release_position(vec2 coord, int part, float start) {
	vec4 info = flight(start, aspect);
	vec2 body = posed(coord, part, start + 0.5).xy;
	return info.xy + rotate_plane(info.w) * body * info.z / vec2(aspect, -1.0);
}

vec2 current(vec2 launch, vec2 target, vec3 seed, float u) {
	vec2 scale = vec2(min(1.0, aspect / 1.6) / aspect, min(1.0, aspect / 1.6));
	float end = 1.0 - u;
	vec2 fall = launch + vec2(-0.27 + 0.029 * seed.y, 0.38 + 0.094 * seed.z) * u * scale;
	float crosswind = 0.72 + 0.354 * sin(PI * u + 0.58) + 0.143 * sin(7.3 * u + 1.45 * phase);
	float drop = -0.261 * end + 0.073 * sin(TAU * u) + 0.041 * sin(10.92 * u - 1.32 * phase) * sin(PI * u);
	vec2 river = target + vec2(-0.721 * end * crosswind, drop) * scale;
	vec2 p = mix(fall, river, smoothstep(0.013, 0.57, u));
	float band = floor(4.0 * seed.x) * 1.570796;
	float turn = 11.4 * u + band + 0.45 * seed.z + phase * 0.85;
	float curl = 4.0 * end * u * (0.011 + 0.018 * seed.y);
	p += vec2(0.72 * cos(turn), sin(turn)) * curl * scale;
	p += sin(vec2(23.0 * u, 32.0 * u) + 41.0 * seed.x) * 0.0027 * scale * sin(PI * u);
	return p;
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec2 coord = vec2(hash(vec2(id, 24.1)), hash(vec2(id, 179.0)));
	vec3 seed = vec3(hash(vec2(id, 76.3)), hash(vec2(id, 399.5)), hash(vec2(id, 53.91)));
	int part = seed.y < 0.74 ? 0 : 1 + int(floor(4.0 * coord.y));
	if (part != 0) {
		coord.y = fract(coord.y * 4.0);
	}
	vec2 pos = vec2(-1.0);
	vec2 velocity = vec2(1.0, 0.0);
	float fade = 0.0;
	float span = 0.88 + 1.55 * pow(seed.z, 4.0);
	if (id < rain_count) {
		// A slow rain of loose grains trails the swimming animal.
		float lifetime = 1.5 + 1.38 * seed.y;
		float age = fract(phase / lifetime + seed.x);
		float start = phase - age * lifetime;
		coord.y = 0.31 + coord.y * 0.21;
		pos = release_position(coord, part, start);
		float drop = min(1.0, aspect / 1.5);
		pos += vec2((-0.093 + 0.032 * seed.z) * age / aspect, (0.092 + 0.162 * seed.y) * age * age) * drop;
		velocity = vec2(-0.067 / aspect, 0.27 * age) * drop / lifetime;
		fade = smoothstep(-2.0, 2.0, start) * (1.0 - smoothstep(12.6, 16.0, start));
		fade *= smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.17, 0.37, pos.y)) *
		        (1.0 - smoothstep(0.39, 1.0, age)) * 0.58;
	} else {
		float x = anatomy(coord, part, 14.0).x;
		float release = dissolve_at(posed(coord, part, dissolve_at(x) + 0.5).x) + (seed.x - 0.5) * 1.01;
		float duration = 3.0 + 1.4 * seed.z + 0.36 * seed.x;
		float u = (phase - release) / duration;
		if (u > 0.0 && u < 1.0) {
			vec2 source = release_position(coord, part, release);
			vec2 end = beacon();
			pos = current(source, end, seed, u);
			velocity = (current(source, end, seed, u + 0.005) - pos) / (0.005 * duration);
			fade = smoothstep(0.0, 0.064, u) * (1.0 - smoothstep(0.964, 1.0, u)) *
			       (1.0 - smoothstep(22.34, 24.29, phase));
		}
	}
	pos.y /= STARFALL_HEIGHT;
	velocity *= atlas / vec2(1.0, STARFALL_HEIGHT);
	float exposure = min(12.0, length(velocity) / 55.0);
	vec2 axis = velocity / max(0.0001, length(velocity));
	vec2 offset = (UV - 0.5) * vec2(span + exposure, span) * 2.0;
	VERTEX = pos * atlas + axis * offset.x + vec2(-axis.y, axis.x) * offset.y;
	float twinkle = 0.62 + 0.38 * sin(phase * 3.4 + 165.5 * seed.z);
	tint = mix(vec3(1.0, 0.56, 0.21), vec3(0.30, 0.857, 1.0), smoothstep(0.49, 0.84, seed.x));
	tint *= fade * twinkle * span / (span + exposure) * 1.14;
}

void fragment() {
	vec2 q = UV - 0.5;
	COLOR = vec4(tint, exp(-20.0 * dot(q, q)));
}
