// Draft writes a moving position once per particle. Relay and Tracers
// then read it at the four vertices of the corresponding billboard.
// The stable id also controls its velocity, palette and lifetime.
uniform int first_mote;
uniform int dust_count;
uniform int bound_motes;

vec4 relay_sample(float id) {
	vec4 n = id*vec4(19.7,47.2,13.1,81.32);
	return fract(52.982*fract(n*0.06711056+0.113));
}

vec4 dust_sample(float id) {
	vec4 n = id*vec4(83.9,17.3,57.8,31.4);
	return fract(52.982*fract(n*0.06711056+0.131));
}

float dust_phase(vec4 sample_id) {
	return (sample_id.x+motion*(0.016+sample_id.z*0.011))*TAU;
}

float jet_progress(vec4 sample_id, float model) {
	float f = fract(sample_id.x+motion*(0.472+0.193*sample_id.z));
	bool reverse = model == BINARY && int(floor(sample_id.y*32.0))%2 == 1;
	return reverse ? 1.0-f : f;
}
