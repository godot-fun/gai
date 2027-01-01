// Body and stardust share the same clock, pivot and stroke. Sampling a
// past beat keeps both ribbons attached as the flukes change pitch.
uniform float swim_time;

mat2 turn(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

float beat_time(float seconds, float calf) {
	return (seconds - 5.58 - 1.72 * calf) * (1.45 + calf * 0.41) + 3.88;
}

mat2 blade_angle(float t) {
	return turn(-0.46 * sin(t - 1.09));
}

vec3 fluke(vec3 p, float t) {
	float u = 0.45 - p.x;
	p.xy = blade_angle(t) * (p.xy + vec2(0.48, 0.0)) - vec2(0.48, 0.0);
	p.y += 0.085 * sin(t - 2.2) + 0.011 * sin(t - 3.0 * u);
	p.z += 0.028 * sin(t * 0.82 - 2.05);
	p.yz = turn(-0.26) * p.yz;
	return p;
}
