uniform sampler2D noise_tile : filter_linear, repeat_enable;

vec3 star_cell(vec2 cell) {
	return textureLod(noise_tile, (cell + 0.5) / vec2(textureSize(noise_tile, 0)), 0.0).gba;
}


float cloud_noise(vec2 p) {
	vec2 local = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return textureLod(noise_tile, (floor(p) + local + 0.5) / vec2(textureSize(noise_tile, 0)), 0.0).r;
}


float fbm(vec2 point, float grain) {
	float result = 0.0;
	float weight = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		result += cloud_noise(point + vec2(1.89, 0.513) * grain) * weight;
		point = point * 2.03 + vec2(7.1, 3.7);
		weight *= 0.5;
	}
	return result;
}


// Stable across changes of trigram, unlike the seeded weather noise.
float paper_hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}


// Premultiplied over, converted back to straight alpha only at the canvas boundary.
vec4 wash(vec4 under, vec3 tint, float amount) {
	return mix(under, vec4(tint, 1.0), clamp(amount, 0.0, 1.0));
}
