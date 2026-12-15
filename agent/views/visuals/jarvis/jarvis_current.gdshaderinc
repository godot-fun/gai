#include "jarvis_field.gdshaderinc"

uniform float direction = 1.0;

// Two crests circulate on each orbit. Use a periodic angle so a crest can
// traverse the seam of the closed mesh without popping.
float orbit_angle(float a) {
	return 2.0 * (a - motion.y * 0.62 * direction + direction * 0.31);
}

float current_strength(float a) {
	float phase = orbit_angle(a);
	return exp2(-8.0 * (1.0 - cos(phase))) + 0.57 * exp2(-1.65 * (1.0 - cos(phase + 0.76 * direction)));
}

vec3 orbit_position(float a, vec2 fiber) {
	float time = motion.y * direction;
	float pitch = 2.0 * a - time * 0.57;
	float wind = 3.0 * a + TAU * fiber.x + time * 0.82;
	float spread = 0.5 + 0.5 * sin(pitch + 0.91 * sin(a + time * 0.35));
	float loose = (1.0 - form.w) * (1.0 - 0.77 * form.z);
	float radius = direction > 0.0 ? 0.911 : 0.96;
	float width = (0.012 + loose * (0.02 + 0.088 * spread)) * (0.18 + fiber.y * 0.82);
	float envelope = 0.041 * loose * sin(pitch + 0.62 * sin(3.0 * a - time));
	float height = 0.104 * loose * sin(3.0 * a + 0.6 * time + direction * 1.7);
	float r = radius + envelope + width * cos(wind);
	vec3 p = vec3(r * cos(a), r * sin(a), height + width * sin(wind));
	return p;
}

// Narrow the stream at both crossings of the line of sight. Even the nearest
// winding of the inclined orbit must leave a clean aperture for the nucleus.
vec3 orbit_bounds(vec3 p) {
	p.z *= 0.24 + 0.76 * smoothstep(0.07, 0.48, abs(p.x));
	return contain(p, 1.009, 0.077);
}

vec3 current_hue(float a, float seed) {
	float cool = 0.46 + 0.34 * sin(3.0 * a + motion.x * 0.44) + 0.15 * seed;
	vec3 color = mix(primary.rgb, secondary.rgb, cool);
	float gold = smoothstep(0.88, 0.95, seed) * (direction > 0.0 ? 0.73 : 1.0);
	return mix(color, signal_color.rgb, gold);
}
