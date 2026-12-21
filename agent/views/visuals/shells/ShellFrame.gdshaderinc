#include "StellarAge.gdshaderinc"
uniform vec2 render_size = vec2(1280.0, 720.0);
// Loop phase in [0, 1); one loop is one mass-loss period.
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 3.0;
uniform float precession_phase = 0.0;

vec2 seed_offset() {
	return vec2(fract(seed * 0.1373), fract(seed * 0.2917)) * 100.0;
}

float hash_value(vec2 p) {
	vec3 h = fract((p.xyx + seed_offset().xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

vec2 rotate(vec2 p, float angle) {
	return vec2(cos(angle) * p.x + sin(angle) * p.y, -sin(angle) * p.x + cos(angle) * p.y);
}

float sky_rotation(float aspect, vec2 orbit, vec2 view) {
	float tilt = 0.16 + 0.40 * hash_value(vec2(9.0));
	float axis = mix(0.5 * PI - tilt, tilt, smoothstep(0.64, 1.26, aspect));
	axis *= hash_value(vec2(11.0)) < 0.5 ? -1.0 : 1.0;
	return axis + 0.055 * orbit.y + 0.22 * view.y;
}

float inclination(vec2 view) {
	return 0.46 + 0.56 * view.y + 0.24 * (1.0 - view.x);
}
