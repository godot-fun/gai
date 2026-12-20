// Scene clock in seconds, fraction of the hold, local seed, visibility.
uniform vec4 voyage;
uniform int subject;
uniform bool shared_stage;
uniform int firmament;
uniform int topography;
uniform int weather;
uniform int camera;
uniform int variant_id;
uniform vec4 nightside;
uniform vec4 air;
uniform vec4 daystar;
uniform vec4 jewel;
uniform float span = 720.0;

bool vista() {
	return subject >= PAGODA && subject <= TRAIN;
}

bool lake() {
	if (subject == STAG) { return true; }
	if (!vista()) { return false; }
	return subject != DUNES && subject != ISLES && subject != REEF && subject != GROVE;
}

bool ocean() {
	return subject == REEF || subject == MANTA || subject == NAUTILUS || subject == MEDUSA;
}

float mirror_x() {
	return camera % 2 == 0 ? 1.0 : -1.0;
}

float scale_y() {
	return 1.0 + 0.43 * (extent.y - 1.0);
}

// Normalised camera travel remains continuous past both ends of a hold.
// Linear drift on distant planes, a wider arc across the foreground.
float track() {
	return (voyage.y - 0.5) * 0.77 + 0.11 * sin(voyage.y * 3.0 - 1.5);
}

float approach() {
	float push = camera < 2 ? 0.13 : (camera < 4 ? -0.21 : 0.32);
	return 1.0 + push * clamp(track(), -1.0, 1.0);
}

float traverse() {
	return (camera < 2 ? 0.41 : (camera < 4 ? 0.25 : -0.18)) * track();
}

float shoreline() {
	return (0.182 + 0.034 * sin(12.4 * voyage.z) + 0.028 * track()) * scale_y();
}

vec2 scene_point(vec2 world, float depth) {
	world.x *= mirror_x();
	world.y -= shoreline();
	world /= mix(1.0, approach(), depth);
	world.x += traverse() * depth;
	return world;
}

vec2 project_point(vec2 p, float depth) {
	p.x -= traverse() * depth;
	p *= mix(1.0, approach(), depth);
	return vec2(p.x * mirror_x(), p.y + shoreline());
}

vec2 sun_position() {
	float x = mix(0.276, 0.452, voyage.z) * min(1.0, extent.x * 0.63);
	float y = -0.169 - 0.042 * cos(voyage.z * 36.0);
	if (!vista()) {
		x = min(0.43 * extent.x, 0.546);
		y = -0.221;
	}
	if (firmament == DAWN) {
		y += 0.132;
	}
	if (subject == TRAIN || subject == BEACON) {
		x *= 0.74;
	}
	return vec2((x - 0.069 * track()) * mirror_x(), (y - 0.096 * track()) * scale_y());
}

float peak(vec3 color) {
	return max(color.x, max(color.y, color.z));
}

float square(float v) {
	return v * v;
}

// Emission is stored before the shared optical pass. Dither only inhabited
// regions, so that a fully extinguished shot stays exactly transparent.
vec3 radiance(vec3 color, vec2 texel) {
	float grain = (hash21(mod(texel, 911.0)) - 0.5) / 255.0;
	vec3 exposed = color * voyage.w;
	return max(vec3(0.0), exposed + grain * smoothstep(0.0, 0.016, peak(exposed)));
}

// The vehicle and the masonry use the same track profile. Keeping it in
// world space makes the wheels touch the rails throughout a camera push.
float rail_height() {
	return (0.244 + 0.016 * sin(voyage.z * 19.3)) * scale_y();
}
