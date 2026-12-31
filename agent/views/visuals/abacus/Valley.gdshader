shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float phase;
uniform float flourish;
uniform bool daylight;
varying vec2 location;
varying flat float role;
varying flat float light;
varying flat float distant;

void vertex() {
	location = VERTEX;
	role = round(COLOR.r * 255.0);
	light = COLOR.g;
	distant = COLOR.b;
	if (role == 7.0) {
		VERTEX.x += 0.211 * sin(phase * 0.39 + VERTEX.y * 2.3);
	}
}

void fragment() {
	vec3 ink = daylight ? vec3(0.072, 0.216, 0.234) : vec3(0.003, 0.022, 0.041);
	vec3 shale = daylight ? vec3(0.3, 0.507, 0.489) : vec3(0.023, 0.117, 0.143);
	vec3 ochre = daylight ? vec3(0.69, 0.343, 0.117) : vec3(1.0, 0.546, 0.15);
	vec3 lamp = daylight ? vec3(1.0, 0.698, 0.27) : vec3(1.0, 0.823, 0.418);
	vec3 fog = daylight ? vec3(0.893, 0.916, 0.811) : vec3(0.064, 0.33, 0.348);
	float opacity = 1.0;
	float t = phase;
	float grain = stone_noise(location * vec2(114.0, 102.0));
	float haze = 1.0 - smoothstep(0.0, 0.51, location.y);
	float candle = 0.82 + 0.11 * sin(4.65 * t + 7.4 * location.y) + 0.27 * flourish;
	vec3 color = ink;
	if (role == 0.0) {
		float vein = stone_noise(location * vec2(39.0, 7.7) + grain * 0.46);
		color = mix(ink, shale, 0.23 + light * vein);
		color += 0.21 * fog * haze;
	} else if (role == 1.0) {
		color = mix(ink, shale, 0.84 * light + 0.26 * grain + 0.42 * UV.y);
	} else if (role == 2.0) {
		color = mix(ink, ochre, (0.042 + 0.19 * grain) * light);
	} else if (role == 3.0) {
		float screen = abs(fract(UV.x * 32.0) - 0.5);
		float windows = 0.56 + 0.44 * smoothstep(0.0, 0.13, screen);
		float paper = stone_noise(vec2(floor(23.0 * UV.x), floor(location.y * 4.0)));
		color = mix(ochre, lamp, UV.y * 0.76) * (0.48 + 0.75 * light) * (0.55 + 0.68 * paper) * candle * windows;
	} else if (role == 4.0) {
		color = mix(ink, mix(ochre, lamp, 0.46 * grain + 0.47 * UV.y), light * (0.73 + 0.34 * grain));
		if (light < 0.34) { opacity = light; }
	} else if (role == 5.0) {
		float r = length(2.0 * UV - 1.0);
		float fire = exp(-r * 3.64) * light * candle;
		float foil = 1.0 - smoothstep(0.093, 0.25, r);
		color = mix(ochre, lamp, clamp(foil + 0.31 * fire, 0.0, 1.0)) + 0.39 * foil;
		opacity = min(1.0, fire + foil) * (1.0 - smoothstep(0.65, 0.98, r));
	} else if (role == 6.0) {
		float foam = stone_noise(vec2(22.0 * UV.x, 3.4 * UV.y + 6.29 * t));
		float stream = 0.42 + 0.47 * sin(47.1 * UV.x + 0.8 * foam);
		color = mix(fog, vec3(0.81, 0.979, 0.912), foam);
		opacity = (0.174 + 0.35 * stream * foam) * sin(PI * UV.x);
	} else if (role == 7.0) {
		float mist = stone_noise(location * vec2(1.86, 7.7) + vec2(0.23 * t, 0.0));
		color = fog;
		vec2 p = UV * 2.0 - 1.0;
		opacity = light * mist * (1.0 - smoothstep(0.16, 1.0, dot(p, p)));
	} else {
		color = mix(ink, shale, grain * light * 0.76);
	}
	color = mix(color, fog, 0.57 * distant + 0.14 * haze);
	COLOR = vec4(color, opacity * COLOR.a * (1.0 - 0.62 * distant));
}
