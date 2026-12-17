// Staff, its suspended dust and the engraved ink all use the same centre line.
// Motion is sampled in the vertex stage, including the spreading waves from actual keys.
uniform vec2 span;
uniform float unit;
uniform float clock;
uniform float motion;
uniform float swell;
uniform float resolve;
uniform vec3 finale;
uniform bool daylight;
uniform vec3 accent;
uniform vec3 gold;
uniform vec3 violet;
uniform vec4 strikes[8]; // horizontal position, time, strength, phase

float bell(float x) {
	return exp2(-x * x);
}

struct Staff {
	float y;
	float space;
	float counterpoint;
	float energy;
};

Staff staff_at(float u) {
	float shake = 0.0;
	float energy = 0.0;
	for (int i = 0; i < 8; ++i) {
		vec4 note = strikes[i];
		float age = clock - note.y;
		if (age >= 0.0 && age < 1.45 && note.z > 0.0) {
			float dx = note.x - u;
			float distance_to_hit = sqrt(dx * dx + 0.00012);
			float wave = (distance_to_hit - age * 0.48) * 13.0;
			float amplitude = note.z * bell(wave) * bell(age * 1.78);
			shake += smoothstep(0.0, 0.058, age) * amplitude * sin(wave * 2.34 + note.w);
			energy += amplitude;
		}
	}
	float a = u * 7.65 - motion * 0.65;
	float b = u * 13.5 + motion * 0.56;
	float spiral = sin(u * 10.8 - motion * 0.62 + 1.9);
	float wave = sin(a - 0.75) * 0.68 + sin(b + 0.64) * 0.32;
	float height = min(span.x * 0.083, span.y * 0.205);
	// Lift the treble register over the moon and open the low register's
	// side of the scene into a much wider swell.
	float high = bell((u - 0.748) * 3.95);
	height *= 1.25 - 0.81 * high;
	float mid = min(span.y * (0.393 - 0.168 * high), 253.0 * unit);
	mid *= 1.0 - smoothstep(0.25, 0.95, resolve);
	float breath = 0.82 + 0.18 * swell;
	float octave = 1.0 - resolve;
	Staff staff;
	staff.y = mid + (height * wave * breath + 12.0 * unit * clamp(shake, -1.0, 1.0)) * octave;
	staff.space = min(15.4 * unit, span.y * 0.042) * (1.03 + 0.39 * spiral + 0.065 * sin(b)) * (1.0 - 0.84 * resolve);
	staff.counterpoint = mid + height * (0.78 * sin(a * 1.24 + 2.2) + 0.30 * sin(b + 2.07)) * octave;
	staff.energy = min(energy, 1.0);
	return staff;
}

vec3 spectrum(float u) {
	float hue = 0.5 + 0.5 * sin(u * 6.8 - 0.55 * motion);
	vec3 cool = mix(accent, violet, smoothstep(0.12, 0.92, hue));
	vec3 tone = mix(cool, gold, 0.82 * bell((u - 0.20 - 0.11 * cos(motion * 0.43)) * 4.9));
	return mix(tone, finale, smoothstep(0.01, 0.74, resolve));
}
