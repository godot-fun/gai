shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float phase;
uniform float ascent;
uniform float unit;
uniform vec2 field;
uniform bool daylight;
uniform vec2 gaze;
uniform float celebration;

varying flat float distance_factor;
varying flat float wick;
varying flat float intensity;
varying flat float dye;

void vertex() {
	float id = float(INSTANCE_ID);
	float offset = hash21(vec2(3.3, id + 17.0));
	float side = mod(id, 2.0) * 2.0 - 1.0;
	float depth = pow(hash21(vec2(id, 11.2)), 3.1);
	float age = fract(offset + ascent * (0.014 + 0.032 * depth + 0.009 * hash21(vec2(id, 5.6))));
	float seed = hash21(vec2(id + 1.0, 51.0));
	float breath = sin(0.84 * phase + 51.0 * offset);
	float width = min(5.36, 0.33 * field.x);
	float x = 0.5 * field.x - (0.33 + seed * width);
	x += (0.6 * age + 0.14) * sin(4.53 * age + id) + 0.11 * breath;
	float height = 0.40 + age * (field.y + 0.68);
	vec2 p = vec2(side * x, field.y * 0.5 - height) + gaze * (0.06 + 0.31 * depth);
	float turn = 0.09 * sin(phase * 1.24 + id) + 0.173 * cos(age * 5.17 + id * 2.7);
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	float size = 0.024 + 0.121 * depth + 0.012 * seed;
	VERTEX = (p + field * 0.5 + spin * ((UV - 0.5) * size * 8.6)) * unit;
	distance_factor = depth;
	dye = seed;
	wick = (0.81 + 0.10 * sin(phase * 4.65 + id * 23.14) + 0.067 * sin(phase * 9.4 + 6.4 * seed));
	float fade = smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(0.81, 0.952, age));
	fade *= smoothstep(0.37, 1.09, field.x * 0.5 - abs(p.x)) * smoothstep(3.91, 5.72, x);
	intensity = (0.49 + depth * 0.41) * fade * smoothstep(16.0, 48.0, unit);
}

void fragment() {
	vec2 p = (UV - 0.5) * 8.6;
	float t = phase;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	// Flared paper panels, a rolled rim and a hanging burner.
	float y = p.y + 0.135 * p.x * p.x;
	float width = 0.614 - 0.084 * p.y;
	float face = abs(p.x) - width;
	vec2 corner = vec2(face, abs(y) - 0.82);
	float radius = length(max(corner + 0.12, vec2(0.0))) + min(max(corner.x, corner.y) + 0.12, 0.0) - 0.12;
	float silk = 1.0 - smoothstep(-pixel * 0.47, pixel * 0.57, radius);
	float rib = abs(fract((p.x / width + 1.0) * 2.0) - 0.5);
	float shade = mix(1.0, 0.79, smoothstep(0.34, 0.48, rib)) - 0.21 * smoothstep(0.16, 0.7, abs(p.x));
	float cap = smoothstep(0.58, 0.78, abs(y));
	float opening = length(vec2(p.x, (p.y - 0.78) * 4.37));
	float bowl = 1.0 - smoothstep(0.41, 0.54 + pixel, opening);
	float r = length(p - vec2(0.03 * sin(t + 21.4 * dye), 0.49));
	float fire = exp(-r * 2.44) * wick;
	float pool = exp(-r * 0.93) * (1.18 + 0.62 * celebration) * wick;
	vec3 saffron = vec3(1.0, 0.471, 0.081);
	vec3 vermilion = vec3(0.886, 0.078, 0.022);
	vec3 leaf = mix(vermilion, saffron, 0.24 + 0.61 * dye);
	vec3 lamp = mix(leaf, vec3(1.0, 0.774, 0.261), smoothstep(-0.62, 0.73, y)) * shade;
	lamp *= 1.0 - 0.52 * cap;
	lamp += vec3(1.0, 0.81, 0.36) * (1.04 * fire + 0.54 * bowl);
	vec3 aura = mix(leaf, vec3(1.0, 0.67, 0.16), clamp(0.26 + 1.3 * pool, 0.0, 1.0));
	if (daylight) {
		lamp = mix(lamp, vermilion, 0.28);
		pool *= 0.29;
	}
	float density = clamp(silk + bowl, 0.0, 1.0);
	float glow = pool * (1.0 - smoothstep(2.26, 3.95, length(p)));
	vec3 color = mix(aura, lamp, density) + vec3(0.58, 0.51, 0.26) * fire;
	float fog = 0.19 * (1.0 - distance_factor);
	COLOR = vec4(color + fog * vec3(0.32, 0.21, 0.27), COLOR.a * intensity * min(1.0, glow + density));
}
