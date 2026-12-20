shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixThunder.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform bool light_mode;
varying flat vec4 strike;
varying flat float age;
varying flat float width;
varying flat float height;
varying flat float extent;

float noise(float x) {
	return fract(sin(x * 17.13) * 1375.68) - 0.5;
}

float arc(float t, float seed) {
	float k = floor(t);
	return mix(noise(k + seed), noise(k + seed + 1.0), fract(t));
}

void vertex() {
	strike = impacts[INSTANCE_ID];
	age = lightning_age(strike);
	width = storm.z * 0.86;
	height = max(strike.y * storm.y, 1.0);
	width = min(width, 0.68 * height);
	// Leave space beyond the antler for the light to decay in every direction.
	extent = height + (strike.w > 3.5 ? width * 0.38 : 0.0);
	VERTEX = vec2(strike.x * storm.x, extent * 0.5) + VERTEX * vec2(width, extent) * float(age < 1.0 && strike.w > 0.0);
}

void fragment() {
	float seed = floor(strike.z * 31.0);
	float y = UV.y * extent;
	float t = min(1.0, y / height);
	float k = arc(t * 5.0, seed) * 0.40 + arc(t * 14.0, seed + 5.0) * 0.15 + arc(t * 53.0, seed + 30.0) * 0.035;
	float d = (UV.x - 0.5 - k * (1.0 - t * t)) * width;
	float radius = length(vec2(d, max(y - height, 0.0)));
	float trunk = exp2(-radius * 0.81) + exp2(-radius * 0.096) * 0.36;
	float fork = abs(d - width * (t - 0.42) * 0.71 - arc(t * 56.0, seed + 9.0) * 12.0);
	float branch = exp2(-fork * 1.13) * smoothstep(0.40, 0.45, t) * (1.0 - smoothstep(0.47, 0.83, t));
	float glow = 1.0 - smoothstep(0.04, 0.85, age);
	glow *= 1.0 - smoothstep(0.0, 0.15, t - age * 18.0);
	if (strike.w < 3.5) {
		glow *= 1.0 - smoothstep(0.94, 1.0, t);
	} else {
		vec2 impact = vec2((UV.x - 0.5) * width, y - height) / max(width, 1.0);
		trunk += exp2(-dot(impact, impact) * 125.0) * 0.67;
	}
	vec3 tint = strike.w > 2.5 ? vec3(1.0,0.32,0.16) : (strike.w > 1.5 ? vec3(0.23,1.0,0.65) : vec3(0.32,0.70,1.0));
	if (strike.w > 3.5) { tint = vec3(0.60, 0.89, 1.0); }
	tint = light_mode ? tint * 0.6 : mix(tint, vec3(1.0), min(trunk, 1.0));
	COLOR = vec4(tint, min(1.0, trunk + 0.66 * branch) * glow * COLOR.a * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
