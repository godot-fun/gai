// The volume, resolved arcs and tracer particles share the same
// rotating coordinates. Lengths here are in neutron-star radii.
const int DIPOLE_ARCS = 14;

// Seed, maximum radius and azimuth of a magnetic meridian.
vec3 dipole_arc(float index) {
	float time = pulsar_path.x;
	float variation = fract(0.185 + 0.754877 * index);
	float extent = 1.47 + 3.38 * variation * variation + 0.28 * sin(0.8 * time + index);
	float azimuth = 2.39996 * index + 0.095 * sin(time * 0.96 + index);
	return vec3(variation, extent, azimuth);
}

float dipole_wave(float index, float axial, float variation) {
	return 7.5 * axial + 3.1 * index + pulsar_path.x * (1.4 + variation);
}

float dipole_radius(float index, float extent, float transverse, float wave) {
	float ripple = sin(wave) + 0.31 * sin(wave * 2.81 + index);
	return extent * transverse * transverse * (1.0 + 0.016 * ripple);
}

vec3 wind_normal(float layer) {
	float precession = 0.19 * pulsar_path.x;
	return vec3(0.106 * cos(precession) + 0.05 * layer, 1.0, 0.164 * sin(precession) + 0.055 * layer);
}

float wind_longitude(float radius, float layer) {
	return -0.51 * pulsar_path.x + 1.61 * log(radius) + 0.12 * layer;
}

float jet_longitude(float log_radius) {
	return 3.8 * pulsar_path.x - 3.2 * log_radius;
}
