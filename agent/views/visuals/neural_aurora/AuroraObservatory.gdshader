shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"

// Plate coordinates are in aperture radii. A material stores emission in
// rgb and occlusion in alpha. Compose nearer surfaces over farther ones.
const vec3 BRONZE = vec3(1.0, 0.414, 0.067);
const vec3 IVORY = vec3(1.0, 0.872, 0.516);
const vec3 INK_BLUE = vec3(0.004, 0.017, 0.043);

vec4 over(vec4 front, vec4 back) {
	return front + (1.0 - front.a) * back;
}

float bearing(vec2 p) {
	return atan(p.y, p.x + 0.000001);
}

vec2 sector(vec2 p, float petals, float offset) {
	float a = bearing(p) + offset;
	float d = TAU / petals;
	float center = floor(a / d + 0.5) * d - offset;
	return turn(-center) * p;
}

vec3 spectrum(float u) {
	vec3 hue = 0.5 + 0.5 * cos(TAU * (u + vec3(0.0, 0.66667, 0.33333)));
	return 0.029 + hue * hue;
}

vec3 point_light(vec2 p, float scale) {
	vec2 q = p / scale;
	float r = length(q);
	float beam = exp(-min(abs(q.x), abs(q.y)) * 27.1 - 3.1 * r);
	return IVORY * (0.67 * beam + 3.4 * exp(-r * 7.31)) + BRONZE * 0.48 * exp(-r * 1.72);
}

// Inverse projection of a tilted plane. Its true perspective is especially
// visible on the moving rim and when a camera passes close to an edge.
vec2 instrument(vec2 p, float pitch, float yaw) {
	vec3 ray = vec3(p, -2.41);
	ray.yz = turn(pitch) * ray.yz;
	ray.xz = turn(yaw) * ray.xz;
	vec3 eye = vec3(0.0, 0.0, 2.41);
	eye.yz = turn(pitch) * eye.yz;
	eye.xz = turn(yaw) * eye.xz;
	return eye.xy - ray.xy * eye.z / min(-0.11, ray.z);
}

#include "res://agent/views/visuals/neural_aurora/AuroraClock.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraGlass.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraRift.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraGravity.gdshaderinc"

void fragment() {
	vec2 p = ((UV - 0.5) * extent - framing.xy) / framing.z;
	float px = 1.0 / (span * framing.z);
	vec4 layer = vec4(0.0);
	if (subject == CLOCK) {
		layer = clockwork(p, px);
	} else if (subject == ROSETTE) {
		layer = cathedral(p, px);
	} else if (subject == RIFT) {
		layer = passageway(p, px);
	} else if (subject == BINARY) {
		layer = binary_system(p, px);
	}
	COLOR = vec4(radiance(layer.rgb, FRAGCOORD.xy), clamp(layer.a, 0.0, 1.0));
}
