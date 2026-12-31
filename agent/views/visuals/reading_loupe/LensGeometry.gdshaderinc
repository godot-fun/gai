uniform vec2 tilt = vec2(0.0);
uniform float camera_distance = 24.0;
uniform float suspension = 0.0;
uniform float stage = 0.0;
uniform float zoom_scale : hint_range(1.0, 1.75) = 1.0;

// Distances are in housing radii. z points towards the viewer. At the
// clear aperture the front surface is flush with the bezel, the rear
// surface is one edge thickness behind it. Both spherical caps are convex.
const float GLASS = 0.918;
const float IOR = 1.52;
const float FRONT_R = 2.15;
const float REAR_R = 3.68;
const float EDGE_DEPTH = 0.118;
const float BARREL_DEPTH = 0.29;
const vec2 KEY_LIGHT = vec2(-0.57, -0.82164);
const vec2 CROSS_LIGHT = vec2(0.82164, -0.57);

float front_center() {
	return -sqrt(FRONT_R * FRONT_R - GLASS * GLASS);
}

float rear_center() {
	return sqrt(REAR_R * REAR_R - GLASS * GLASS) - EDGE_DEPTH;
}

// Back-project through the tilted front face or a parallel plane at depth.
// The undistorted screen coordinate p is kept separately for reading.
vec2 plane(vec2 p, float nz, float depth) {
	vec2 xy = p * ((camera_distance * nz + depth) / (camera_distance * nz - dot(p, tilt))) + tilt * depth;
	return xy + tilt * (dot(xy, tilt) / (1.0 + nz) / nz);
}

// Two directions of the same rotation as plane() and LensPose.project().
vec3 to_lens(vec3 v, float nz) {
	float z = dot(v.xy, tilt);
	return vec3(v.xy - tilt * (v.z + z / (1.0 + nz)), nz * v.z + z);
}

vec3 to_room(vec3 v, float nz) {
	float z = dot(v.xy, tilt);
	return vec3(v.xy + tilt * (v.z - z / (1.0 + nz)), nz * v.z - z);
}

// The helical seat raises the cell inside the stationary rim as the
// focus dial turns. The clear aperture, the caustic and the camera all
// reference the same moving optical plane. Use the barrel for its shadow.
float cell_extension() {
	float cam = smoothstep(1.0, 1.75, zoom_scale);
	return cam * (0.071 + 0.004 * suspension);
}

float barrel_height() {
	float clearance = 0.78 + 0.138 * (1.0 - smoothstep(0.12, 0.80, stage)) + 0.054 * suspension;
	return clearance + length(tilt);
}

float page_depth() {
	return barrel_height() + cell_extension() * sqrt(1.0 - dot(tilt, tilt));
}

// Sphere intersections measured from a nearby point on a ray. The sign
// chooses the front or back intersection. No marching or depth texture.
vec3 hit_cap(vec3 origin, vec3 dir, float z, float radius, float side) {
	vec3 offset = vec3(0.0, 0.0, z) - origin;
	float t = dot(offset, dir);
	float root = sqrt(max(0.0, radius * radius + t * t - dot(offset, offset)));
	return origin + dir * (t + side * root);
}

struct GlassPath {
	vec3 front;
	vec3 normal;
	vec3 inside;
	vec3 rear;
	vec3 back_normal;
	vec3 outgoing;
};

// The camera and the light source both use this exact two-interface path.
// Normals face the incident medium at each interface.
GlassPath enter_glass(vec3 front, vec3 normal, vec3 incident, float index) {
	GlassPath path;
	path.front = front;
	path.normal = normal;
	path.inside = refract(incident, path.normal, 1.0 / index);
	path.rear = hit_cap(front, path.inside, rear_center(), REAR_R, 1.0);
	path.back_normal = (vec3(0.0, 0.0, rear_center()) - path.rear) / REAR_R;
	path.outgoing = refract(path.inside, path.back_normal, index);
	return path;
}

GlassPath through_glass(vec3 front, vec3 incident, float index) {
	vec3 normal = (front - vec3(0.0, 0.0, front_center())) / FRONT_R;
	return enter_glass(front, normal, incident, index);
}

vec2 hit_page(GlassPath path, float nz, float height) {
	vec3 origin = to_room(path.rear, nz);
	vec3 dir = to_room(path.outgoing, nz);
	return tilt * cell_extension() + origin.xy + dir.xy * ((height + origin.z) / max(-dir.z, 0.001));
}

// Unpolarized dielectric Fresnel. Input cosines come from Snell's law.
// A vanishing transmitted direction at total internal reflection gives 1.
float dielectric(float ci, float ct, float index) {
	float rs = (ci - index * ct) / max(0.0001, ci + index * ct);
	float rp = (index * ci - ct) / max(0.0001, index * ci + ct);
	return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}

float front_fresnel(float cosine) {
	float transmitted = sqrt(1.0 - (1.0 - cosine * cosine) / (IOR * IOR));
	return dielectric(cosine, transmitted, IOR);
}

// Remove the lens's on-axis magnification and translation from the page
// intersection. The requested zoom and cursor can then be applied exactly
// once. Off-axis aberration and the glass thickness remain in the image.
varying vec3 page_calibration;

vec2 camera_landing(vec2 p, float nz, float height) {
	vec3 direction = to_lens(normalize(vec3(p, -camera_distance)), nz);
	vec3 entry = hit_cap(vec3(plane(p, nz, -cell_extension()), 0.0), direction, front_center(), FRONT_R, -1.0);
	return hit_page(through_glass(entry, direction, IOR), nz, height);
}

vec3 calibrate_page(float nz, float height) {
	vec2 chief = camera_landing(vec2(0.0), nz, height);
	vec2 dx = camera_landing(vec2(0.05, 0.0), nz, height) - camera_landing(vec2(-0.05, 0.0), nz, height);
	vec2 dy = camera_landing(vec2(0.0, 0.05), nz, height) - camera_landing(vec2(0.0, -0.05), nz, height);
	return vec3(chief, 0.20 / max(0.1, dx.x + dy.y));
}
