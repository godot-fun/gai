// Each track, its moving light and the spiralling dust left behind it
// share this orbit in camera space. The cool pilot is half a turn ahead.
uniform float orbit_clock;
// Camera bank, change in inclination phase and progress toward the seal.
uniform vec4 orbit_view;
const float PILOT_SPEED = 0.345;

// Tilt on screen, sine of inclination, orbital radius, phase in radians.
vec4 flight_track(bool companion, float time, float latch) {
	float angle = 0.13 + time * PILOT_SPEED + orbit_view.z;
	float tilt = -0.46 + 0.115 * sin(0.18 * time);
	float pitch = 0.225 + 0.046 * sin(0.22 * time - 0.41);
	float radius = 1.429;
	if (companion) {
		angle += PI;
		tilt = 0.52 + 0.087 * sin(0.25 * time);
		pitch = 0.36;
		radius = 1.315;
	}
	// At the end both planes face the camera. Correct for perspective:
	// a circle in the equatorial plane projects slightly inside the limb.
	tilt = mix(tilt + orbit_view.x, 0.0, latch);
	pitch = mix(max(0.094, pitch + orbit_view.y), 1.0, latch);
	radius = mix(radius, eye / focal_length(), latch);
	return vec4(tilt, pitch, radius, angle + 2.92 * latch);
}

vec4 flight_plane(bool companion, float time) {
	return flight_track(companion, time, orbit_view.w);
}

vec3 orbit_position(float angle, float tilt, float pitch, float radius) {
	vec2 axis = vec2(cos(tilt), -sin(tilt));
	vec3 x = vec3(axis, 0.0);
	vec3 y = vec3(axis.y, -axis.x, 0.0) * pitch;
	y.z = sqrt(max(0.0, 1.0 - pitch * pitch));
	return (x * cos(angle) + y * sin(angle)) * radius;
}

vec3 pilot_position(bool companion) {
	vec4 plane = flight_plane(companion, orbit_clock);
	return orbit_position(plane.w, plane.x, plane.y, plane.z);
}

// Project each beacon once per vertex. Its image can graze the outer
// instruments only while the source clears the planet's silhouette.
vec3 beacon_image(vec3 point) {
	vec2 image = project_point(point);
	float apparent = globe_visibility(point, image, radius_px * 0.18);
	return vec3(image, apparent * (light_theme ? 0.21 : 1.0));
}

vec3 bounced_light(vec2 screen, vec3 amber, vec3 blue) {
	vec2 a = screen - amber.xy;
	vec2 b = screen - blue.xy;
	float hot = amber.z / (1.0 + 5.9 * dot(a, a));
	float cool = blue.z / (1.0 + 5.9 * dot(b, b));
	return signal_color * hot + beam * cool;
}
