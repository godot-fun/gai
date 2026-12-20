// Tool events illuminate only a narrow band of cloud and nearest scales.
uniform vec4 impacts[3];
uniform vec4 storm;
uniform bool flashing;

float lightning_age(vec4 hit) {
	return clamp((storm.w - hit.z) / 0.96, 0.0, 1.0);
}

float lightning_light(vec2 at) {
	float shine = 0.0;
	if (flashing) {
		for (int i = 0; i < 3; i++) {
			vec4 hit = impacts[i];
			float age = lightning_age(hit);
			vec2 d = (at - hit.xy * storm.xy) / max(storm.z, 1.0);
			shine += exp2(-4.0 * d.x * d.x - 0.58 * d.y * d.y) * (1.0 - smoothstep(0.03, 0.73, age)) * float(hit.w > 0.0);
		}
	}
	return min(1.0, shine);
}
