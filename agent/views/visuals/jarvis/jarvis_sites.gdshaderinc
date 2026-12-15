#include "jarvis_metal.gdshaderinc"

// One 96 x 9 float texture holds each spring site exactly once. All meshes,
// including the emissive packets, solve their end positions from this table.
uniform sampler2D lattice : filter_nearest, repeat_disable;
const int HUBS = 12;
const int ANCHORS = 96;

vec4 read_site(int index) {
	return texelFetch(lattice, ivec2(index, 0), 0);
}

vec4 route(int index) {
	return texelFetch(lattice, ivec2(index, 1), 0);
}

// Coordinate along the nerve, signed speed, event kind and strength.
vec4 signal_at(int hub, int lane) {
	return texelFetch(lattice, ivec2(hub, lane + 2), 0);
}

vec4 wiring(int index) {
	return texelFetch(lattice, ivec2(index % ANCHORS, 4 + index / ANCHORS), 0);
}

float reconnect(vec4 bond) {
	return bond.z > 0.0 ? smoothstep(0.0, 0.79, motion.x - bond.z) : 1.0;
}

float unpack(float t) {
	return smoothstep(0.27, 0.66, t) + 0.092 * bell((t - 0.664) / 0.085);
}

vec3 deploy(vec3 p, float offset) {
	float grow = unpack(deployment - offset);
	p.xy = turn((1.0 - grow) * 1.19) * p.xy;
	return p * max(0.0001, grow);
}

vec3 clamp_site(vec3 p) {
	float r = length(p);
	float e = max(0.0, r - 1.16);
	return p * (1.0 - sq(e) / ((e + 0.112) * max(0.001, r)));
}

float hub_radius(int i, float extension) {
	return (0.065 + 0.016 * cos(float(i) * PI)) * (1.0 + 0.27 * extension) * (1.0 + 0.21 * (1.0 - detail));
}

vec3 anchor(int i) {
	vec3 p = clamp_site(deploy(read_site(i).xyz, i < HUBS ? 0.0 : 0.062));
	if (i < HUBS) {
		// Leave room for the tilted outer gimbal, even with the enlarged
		// small-screen optic. Constrain the projected silhouette, not just XYZ.
		float extension = route(i).y;
		float radius = hub_radius(i, extension) * mix(1.12, 1.97, smoothstep(0.0, 0.6, extension));
		float limit = 1.344 * (1.0 - p.z / camera_distance) - radius;
		float r = length(p.xy);
		float extra = max(0.0, r - limit + 0.054);
		p.xy *= 1.0 - sq(extra) / ((extra + 0.054) * max(0.0001, r));
	}
	return p;
}

// A port follows the local surface normal. Its optic rolls forward only
// while servicing a call or responding to a nearby pointer.
mat3 port_basis(int id, vec3 center) {
	float t = motion.y * 0.42 + float(id) * 2.39996;
	float track = max(route(id).y, attention(center));
	vec3 forward = safe_unit(center + vec3(0.32 * sin(t), 0.27 * cos(t), 0.55));
	vec3 aim = vec3(0.29 * sin(t), 0.21 * cos(t), 1.0);
	forward.z = max(0.047, forward.z);
	forward = safe_unit(mix(forward, aim, 0.24 + 0.63 * track));
	forward = safe_unit(mix(forward, vec3(0.0, 0.0, 1.0), form.w));
	vec3 right = safe_unit(cross(vec3(0.0, 1.0, 0.0), forward));
	return mat3(right, cross(forward, right), forward);
}

// Fine sites follow their parent fork. A fraction of the links periodically
// release, follow a second fork and settle. Every joining fiber evaluates the
// identical trajectory so that a tip never gets left behind.
vec3 bud(int parent, vec4 bond, float seed) {
	vec3 a = read_site(parent).xyz;
	vec3 b = mix(read_site(int(bond.x)).xyz, read_site(int(bond.y)).xyz, reconnect(bond));
	float q = seed * TAU;
	float t = motion.x * (0.31 + seed * 0.27);
	float renewal = 0.5 + 0.5 * sin(motion.x * 0.124 + q);
	float s = 0.28 + 0.44 * sin(q + 0.4 * cos(t)) + 0.24 * renewal;
	// On a stretched connection the bud stays attached to its own arm.
	// Bound its reach before adding local drift, even if the neighbor
	// moves to the far side of the volume during a change of shape.
	float span = length(b - a);
	vec3 stem = mix(a, b, s * min(1.0, 0.48 / max(0.001, span)));
	vec3 offset = vec3(sin(q * 3.7 + t), cos(q * 5.1 + 0.86 * t), sin(t + 16.0 * q));
	offset += 0.29 * sin(a.zxy * 5.0 + motion.y + offset.yzx);
	stem += offset * (0.071 + seed * 0.071) * (1.0 - 0.74 * form.w) * (1.0 - 0.47 * form.z);
	return clamp_site(deploy(stem, 0.115 + 0.045 * seed));
}

float size_at(float start) {
	return start <= 0.0 ? 1.0 : smoothstep(0.0, 0.37, motion.x - start);
}

// Deliberately keep the center of the optic visible when an outer node
// crosses the near side. Only the geometry shrinks. Its surface stays solid.
float aperture_clearance(vec3 p) {
	float d = length(p.xy) / (1.0 - p.z / camera_distance);
	return smoothstep(optics.x * 0.66, optics.x * 1.36, d);
}

// The main cable and all its helices emerge from under the armored mantle.
vec3 nerve(vec3 tip, int id, float u) {
	float seed = float(id) * 2.39996;
	float t = motion.y * 0.84;
	float wind = 0.94 + 0.67 * form.x - 1.98 * form.y + 0.13 * form.z;
	float bend = mix(wind + 0.34 * sin(t * 0.4 + seed), 0.56, form.w);
	float bow = sin(PI * u);
	float twist = (1.0 - u) * bend + 0.097 * bow * sin(5.2 * u + seed + t) * (1.0 - form.w);
	float r = length(tip.xy);
	float root = min(optics.x * 0.69, r);
	vec2 radial = tip.xy / max(0.00001, r);
	float distance_along = mix(root, r, u);
	float z = mix(-0.058 * unpack(deployment), tip.z, u * (1.44 - 0.44 * u));
	z += bow * (0.11 * sin(seed + t * 0.63) - 0.085) * (1.0 - form.w) * unpack(deployment);
	return vec3(turn(twist) * radial * distance_along, z);
}

float packet_light(float u, vec4 packet) {
	float d = (packet.x - u) * sign(packet.y);
	return packet.w * (bell(d * 12.0) + 0.55 * bell((d - 0.09) * 6.0));
}

vec3 packet_color(vec4 packet) {
	return packet.z < -0.5 ? FAULT : (packet.z > 0.5 ? GOLD : primary.rgb);
}

// A traveling source lights neighboring ceramic and titanium in world space.
vec3 illumination(vec3 p, int id) {
	vec3 tip = anchor(id);
	vec4 outflow = signal_at(id, 0);
	vec4 back = signal_at(id, 1);
	vec4 packet = back.w > 0.0 ? back : outflow;
	vec3 source = nerve(tip, id, packet.x);
	vec3 d = p - source;
	vec3 near_light = packet_color(packet) * (packet.w * exp2(-42.0 * dot(d, d)));
	vec3 to_tool = p - tip;
	return 0.68 * near_light + GOLD * (route(id).x * 0.53 * exp2(-19.0 * dot(to_tool, to_tool)));
}
