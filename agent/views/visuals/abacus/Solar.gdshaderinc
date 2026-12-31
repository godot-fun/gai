// Screen coordinates in rod pitches, measured from the moving hub.
uniform vec2 field;
uniform vec2 core;
uniform float time;
uniform float bearing;
uniform float polarity = 1.0;
uniform bool daylight;
uniform sampler2D grain : filter_linear, repeat_enable;

const vec3 FIRE = vec3(1.0, 0.241, 0.021);
const vec3 SUN = vec3(1.0, 0.749, 0.205);
const vec3 ICE = vec3(0.018, 0.639, 0.92);
const vec3 MOON = vec3(0.258, 1.0, 0.857);
const vec3 WHITE = vec3(1.0, 0.99, 0.829);
const mat2 OCTAVE = mat2(vec2(1.64, 1.26), vec2(-1.26, 1.64));

mat2 rot(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

float noise_at(vec2 q) {
	return textureLod(grain, (q + 0.5) / 256.0, 0.0).r;
}

// Advection in the plane of the dial. The last two octaves break the
// smooth silhouettes of the jets into fine, wind-torn edges.
float smoke(vec2 q) {
	float v = 0.516 * noise_at(q);
	q = OCTAVE * q;
	v += 0.258 * noise_at(q);
	q = OCTAVE * q;
	v += 0.129 * noise_at(q);
	q = OCTAVE * q;
	v += 0.065 * noise_at(q) + 0.032 * noise_at(OCTAVE * q);
	return v;
}

float line(float d, float half_width, float pixel) {
	return 1.0 - smoothstep(max(0.0, half_width - pixel * 0.64), half_width + pixel, abs(d));
}

// Convert a high dynamic range emission to a translucent canvas pass.
vec4 emission(vec3 radiance) {
	float energy = max(radiance.r, max(radiance.g, radiance.b));
	vec3 rgb = radiance / max(0.0001, energy);
	rgb = mix(rgb, vec3(1.0, 0.995, 0.922), smoothstep(1.12, 4.93, energy));
	return vec4(rgb, 1.0 - exp(-energy * 1.56));
}
