// Time from contact, centre separation in stellar radii, true longitude,
// orbital angular velocity. All three passes use this same orbit.
uniform vec4 binary_orbit = vec4(-138.0, 11.8, 0.0, 0.0);

float pair_visibility() {
	return smoothstep(-24.0, -21.2, binary_orbit.x);
}

vec3 orbital_axis(float angle) {
	return vec3(-sin(angle), 0.0, cos(angle));
}

// The camera tracks the first star until the companion sweeps into view.
// Its final target is the shared barycentre. The lighter star moves farther.
vec3 primary_position() {
	float shift = 0.46 * smoothstep(-24.0, -18.0, binary_orbit.x);
	return orbital_axis(binary_orbit.z) * (binary_orbit.y * shift);
}

vec3 secondary_position() {
	return primary_position() - orbital_axis(binary_orbit.z) * binary_orbit.y;
}

float tidal_strain() {
	float d = max(2.28, binary_orbit.y);
	return pair_visibility() * pow(2.28 / d, 2.62);
}

// The long axes add up to 2.28 radii at contact. Compensating the
// transverse radii preserves volume during the tidal distortion.
vec2 star_axes(float radius, float extension) {
	float major = radius + extension * tidal_strain();
	return vec2(major, radius * sqrt(radius / major));
}

float companion_spin() {
	return -1.83 * binary_orbit.x + 0.81;
}

float expanding_radius(float t) {
	float expansion = 0.5 * (t - 4.0 + sqrt((t - 4.0) * (t - 4.0) + 0.81));
	return (0.63 + 1.35 * t) * exp(0.134 * expansion);
}

float ejecta_extent() {
	return expanding_radius(max(0.0, binary_orbit.x));
}

float remnant_visibility() {
	return 1.0 - smoothstep(19.0, 29.7, binary_orbit.x);
}

vec3 binary_centre() {
	return primary_position() - orbital_axis(binary_orbit.z) * (0.46 * binary_orbit.y);
}

// Unwind two material streams into a radial coordinate system. The
// angular lag increases as gas gets farther from the rotating source.
float tail_winding() {
	return 1.0 + 0.47 * smoothstep(-18.0, -1.0, binary_orbit.x);
}

float tail_lag(float r) {
	return tail_winding() * (1.86 * log(max(0.41, r)) + 0.46 * (r - 1.0));
}

float tail_gradient(float r) {
	return tail_winding() * (1.86 / max(0.41, r) + 0.46);
}

float tail_radius() {
	return 0.5 * max(2.28, binary_orbit.y) * (1.0 + 0.86 * max(0.0, binary_orbit.x));
}
