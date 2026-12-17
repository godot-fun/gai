// Shared timing, colour and noise for the three depths of the scene.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float motion;
uniform float swell;
uniform float resolve;
uniform bool daylight;
uniform vec3 amber;
uniform vec3 lagoon;
uniform vec3 finale;
uniform vec4 strikes[8];

float bell(float d) {
	return exp2(-d * d);
}

float noise_at(vec2 p) {
	return texture(grain, p * (1.0 / 256.0)).r;
}

// Rotate each octave to avoid straight rows of cloud and mineral flecks.
float marble(vec2 p) {
	mat2 turn = mat2(vec2(1.62, 1.25), vec2(-1.25, 1.62));
	float n = 0.50 * noise_at(p);
	p = turn * p;
	n += 0.265 * noise_at(p);
	p = turn * p;
	n += 0.142 * noise_at(p);
	p = turn * p;
	return n + 0.093 * noise_at(p);
}

// Travel outwards from an impacted key in both directions. A strike's
// weight governs its radiance, never its arrival time at a given position.
float resonance(float u, float lag) {
	float light = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 hit = strikes[i];
		float age = clock - hit.y - lag;
		if (hit.z > 0.0 && age >= 0.0 && age < 1.6) {
			float front = abs(u - hit.x) - 0.42 * age;
			light += hit.z * bell(front * 25.0) * bell(age * 1.44) * smoothstep(0.0, 0.07, age);
		}
	}
	return min(light, 1.0);
}
