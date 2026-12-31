shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform bool daylight;
uniform vec2 field;
uniform vec2 strike;
uniform float phase;
uniform float exposure;
uniform float failure;
uniform vec4 impulse;
uniform float held;
uniform float resonance;

float etch(float d, float pixel) {
	return 1.0 - smoothstep(0.004, 0.007 + pixel, abs(d));
}

// A tool draws two rotating arcs around the exact spindle. On success
// the arcs open into a ring of sparks at the committed rod, even if the
// next incoming chunk is already moving the focus elsewhere.
vec2 seal(vec2 q, float pixel, float hold, float age) {
	float r = length(q);
	if (r > 3.4 || hold <= 0.002) { return vec2(0.0); }
	float a = atan(q.y, q.x + 0.00001);
	float aperture = 0.439 + (1.0 - pow(1.0 - age, 3.0)) * 1.42;
	float spin = phase * 2.26 + age * 1.84;
	float d = r - aperture;
	float arc = 0.5 + 0.5 * cos(2.0 * (a + spin));
	float window = smoothstep(0.13, 0.49, arc);
	float track = etch(d, pixel) * (0.21 + 0.74 * window);
	track += 0.76 * etch(d - 0.058, pixel) * (1.0 - window);
	float spokes = abs(fract((a - spin * 0.28) * 24.0 / TAU + 0.5) - 0.5) * TAU * r / 24.0;
	track += etch(spokes, pixel) * (1.0 - smoothstep(0.021, 0.027 + pixel, abs(d + 0.04))) * 0.83;
	float halo = exp(-abs(d) * 17.0) * (0.11 + arc * 0.27);
	vec2 axis = vec2(cos(spin), -sin(spin)) * aperture;
	float flare = min(length(q - axis), length(q + axis));
	float spark = exp(-flare * 11.0) + 0.89 * exp(-flare * 34.0);
	if (age > 0.0) {
		float cell = 47.0 * a / TAU;
		vec2 id = vec2(floor(cell), 9.43);
		float seed = hash21(id);
		float radius = 0.4 + (3.16 - seed * 2.54) * (1.0 - pow(1.0 - age, 2.4));
		float offset = (fract(cell) - 0.13 - hash21(id + 2.2) * 0.73) * TAU * r / 47.0;
		float motes = length(vec2(offset, 0.41 * (r - radius)));
		spark += 1.33 * exp(-26.0 * motes) + etch(motes, pixel);
		track *= 0.66;
	}
	return vec2(track + halo, spark) * hold;
}

void fragment() {
	vec2 p = (UV - 0.5) * field;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float r = length(p - strike);
	float flash = max(resonance, failure);
	float wave = exp(-abs(r - (1.0 - flash) * 1.86) * 49.0) * flash * flash;
	float glow = exp(-r * 5.0) * (held * 0.65 + 0.74 * flash);
	vec2 etching = seal(p - strike, pixel, held, 0.0);
	float burst = impulse.w * smoothstep(0.0, 0.09, impulse.z) * (1.0 - smoothstep(0.12, 0.73, impulse.z));
	etching += seal(p - impulse.xy, pixel, burst, impulse.z);
	float bright = wave * 0.41 + etching.y;
	float ink = etching.x + bright + glow;
	vec3 gold = daylight ? vec3(0.854, 0.292, 0.024) : vec3(1.0, 0.71, 0.23);
	vec3 jade = daylight ? vec3(0.009, 0.429, 0.49) : vec3(0.23, 0.989, 0.925);
	vec3 light = daylight ? vec3(0.66, 0.337, 0.044) : vec3(1.0, 1.0, 0.88);
	vec3 color = etching.x * mix(gold, jade, 0.22) + light * bright + 0.5 * (gold + jade) * glow;
	color = mix(color / max(0.0001, ink), vec3(1.0, 0.186, 0.061), failure);
	// Leave space for the inlaid numerals and keep the stroke translucent.
	float opacity = min(0.9, ink * 0.79) * smoothstep(0.12, 0.27, r);
	COLOR = vec4(color, COLOR.a * opacity * exposure);
}
