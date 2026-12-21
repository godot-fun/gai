// Distance from the origin, optical centre offset in screen heights, cycle.
uniform vec4 camera_path = vec4(1.13, 0.0, 0.0, 0.0);
uniform vec4 camera_attitude = vec4(0.0);
uniform vec2 stellar_radii = vec2(0.0002, 0.50);
uniform float blast_age = -55.0;
uniform float stellar_cycle = 0.0;
// Seconds into the final orbit, camera longitude, rotation of the star.
uniform vec3 pulsar_path = vec3(-84.0, 0.0, 0.0);
// Seconds into the return, observer radius in Schwarzschild radii,
// fraction of the collapsed remnant visible behind the outflow.
uniform vec3 horizon_path = vec3(-146.0, 8308.0, 0.0);
uniform vec3 magnetic_axis = vec3(0.0, 0.5, 0.8660254);
// Four mass-loss periods, in seconds, matching Shells.PRECESSION_SECONDS.
const float STELLAR_SECONDS = 84.0;
const float FIELD_SCALE = 1.45;
const float LANDSCAPE_FIELD_SCALE = 0.78;
float field_height(float aspect) {
	return FIELD_SCALE * mix(1.0, LANDSCAPE_FIELD_SCALE, smoothstep(0.9, 1.45, aspect)) * max(1.0, 0.63 / aspect);
}

float focal_length(float aspect) {
	// Open the field of view a little as the arch fills the frame.
	float low = smoothstep(0.65, 0.97, stellar_radii.x / camera_path.x);
	return 1.13 / field_height(aspect) * mix(1.0, mix(0.715, 0.89, smoothstep(0.56, 1.28, aspect)), low);
}
float pulse_window(float t, vec4 bounds) {
	return smoothstep(bounds.x, bounds.y, t) * (1.0 - smoothstep(bounds.z, bounds.w, t));
}

#include "MergerFrame.gdshaderinc"

float pulsar_window() {
	return pulse_window(pulsar_path.x, vec4(0.0, 6.8, 119.0, 126.0));
}

// Signed separation in shock radii. A negative value places the observer
// inside the ejecta. The two crossings have opposite directions.
float front_distance() {
	return camera_path.x / stellar_radii.y - 1.0;
}

float engulfment() {
	float d = front_distance() / 0.048;
	return pulse_window(blast_age, vec4(1.0, 2.0, 4.4, 5.6)) * exp(-d * d);
}

vec2 spin(vec2 p, float a) {
	return vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
}

// Right-handed coordinates. The camera starts on +Z, travels north over
// the photosphere and returns to the polar axis before the outward turn.
vec3 eye_position() {
	vec3 eye = vec3(0.0, spin(vec2(0.0, camera_path.x), -camera_attitude.x));
	eye.xz = spin(eye.xz, pulsar_path.y);
	return eye;
}

vec3 sightline(vec2 screen, float focal) {
	vec3 ray = normalize(vec3(screen - camera_path.yz, -focal));
	ray.xy = spin(ray.xy, camera_attitude.z);
	ray.yz = spin(ray.yz, camera_attitude.y - camera_attitude.x);
	ray.xz = spin(ray.xz, mod(camera_attitude.w, TAU) + pulsar_path.y);
	return ray;
}

// Inverse of sightline, for the particles and the unresolved stellar core.
vec3 camera_space(vec3 offset) {
	offset.xz = spin(offset.xz, -mod(camera_attitude.w, TAU) - pulsar_path.y);
	offset.yz = spin(offset.yz, camera_attitude.x - camera_attitude.y);
	offset.xy = spin(offset.xy, -camera_attitude.z);
	return offset;
}

float near_surface() {
	return smoothstep(0.44, 0.95, stellar_radii.x / camera_path.x);
}
