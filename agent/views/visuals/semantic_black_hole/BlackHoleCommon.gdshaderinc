// Positions use short-edge units. Positive local y points towards the near side of the disk.
uniform vec2 extent = vec2(1.77778, 1.0);
uniform vec2 axis = vec2(1.0, 0.0);
uniform float inclination = 0.22;
uniform float horizon = 0.115;
uniform float age;
uniform float orbit_time;
uniform float disk_energy;
uniform float reasoning_density;
uniform float context_density;
uniform float jet_energy;
uniform vec2 gate;
uniform float gate_open;
uniform vec4 gate_color : source_color;
uniform float success_return;
uniform float return_progress;
uniform vec4 echoes[2]; // xy = origin, z = distance travelled, w = brightness
uniform float completion;
uniform float failure_shock;
uniform float error_completion;
uniform vec4 accent_color : source_color;
uniform vec4 success_color : source_color;
uniform vec4 error_color : source_color;

vec2 perpendicular(vec2 v) {
	return vec2(-v.y, v.x);
}

vec2 to_disk(vec2 p) {
	return vec2(dot(p, axis), dot(p, perpendicular(axis)));
}

vec2 rotate_by(vec2 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float bell(float x) {
	return exp(-x * x);
}

float peak(vec3 v) {
	return max(v.r, max(v.g, v.b));
}

float collapse() {
	return smoothstep(0.05, 0.59, completion);
}

float ignition() {
	return smoothstep(0.515, 0.592, completion) * (1.0 - smoothstep(0.604, 0.80, completion));
}

vec3 ice() {
	return mix(vec3(0.19, 0.58, 1.0), accent_color.rgb, 0.20);
}

vec3 finale_color() {
	return mix(vec3(1.0, 0.81, 0.56), error_color.rgb, error_completion);
}

// The two polar plumes share their centreline with the ejected particles.
float jet_reach() {
	return 0.53 * min(extent.x / max(abs(axis.y), 0.01), extent.y / max(abs(axis.x), 0.01));
}

float jet_midline(float d, float side) {
	return side * d * (0.049 * sin(15.0 * d - age * 2.9) + 0.013 * cos(43.0 * d - age * 4.6));
}

vec3 jet_color(float side) {
	return mix(vec3(0.20, 0.34, 1.0), vec3(1.0, 0.207, 0.035), step(0.0, side));
}

// An inbound packet starts at the satellite and curls onto the photon ring.
vec2 path_direction(vec2 start, float t) {
	return rotate_by(start / max(length(start), 0.001), 1.19 * t * t);
}

vec2 transfer_point(vec2 start, float progress) {
	float t = progress * (0.48 + 0.52 * progress);
	return path_direction(start, t) * mix(length(start), horizon, t);
}
