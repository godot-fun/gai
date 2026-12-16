// The guide, its pilot and all of its ejecta share a plane in 3D.
// X and Y below span that plane in the camera's Y-up frame.
uniform float orbit_clock;
const float GUIDE_RADIUS = 1.429;
const float PILOT_SPEED = 0.345;

float guide_tilt() {
	return -0.46 + 0.115 * sin(0.18 * orbit_clock);
}

float guide_pitch() {
	return 0.225 + 0.046 * sin(0.22 * orbit_clock - 0.41);
}

float pilot_angle() {
	return 0.13 + orbit_clock * PILOT_SPEED;
}

vec3 orbit_position(float angle, float tilt, float pitch, float radius) {
	vec2 axis = vec2(cos(tilt), -sin(tilt));
	vec3 x = vec3(axis, 0.0);
	vec3 y = vec3(axis.y, -axis.x, 0.0) * pitch;
	y.z = sqrt(max(0.0, 1.0 - pitch * pitch));
	return (x * cos(angle) + y * sin(angle)) * radius;
}
