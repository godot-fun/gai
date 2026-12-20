shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"

// Companion silhouettes share the same
// light field as their hosts, before refraction, bloom and water reflections.
uniform int visitor;
uniform int backdrop;
uniform bool whale_pair;
uniform float visit_time;
uniform float presence;
uniform float span = 720.0;

const int WHALE = 1;
const int BUTTERFLIES = 2;
const int SHOAL = 3;
const int LANTERNS = 4;
const int CRANES = 5;
const int COMETS = 6;

varying flat float patch_id;
varying vec3 pigment;
varying float intensity;

float thread(float y, float thickness) {
	float w = max(thickness, fwidth(y));
	return exp(-abs(y) / w) * thickness / w;
}

#include "res://agent/views/visuals/neural_aurora/AuroraWhale.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraSwarm.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraSky.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraFlock.gdshaderinc"

void vertex() {
	float id = float(INSTANCE_ID);
	patch_id = id;
	vec3 hue;
	float power;
	vec2 p;
	if (visitor == BUTTERFLIES) {
		p = swarm(id, UV, hue, power);
	} else if (visitor == SHOAL) {
		p = shoal(id, UV, hue, power);
	} else if (visitor == LANTERNS) {
		p = lantern(id, UV, hue, power);
	} else if (visitor == CRANES) {
		p = crane(id, UV, hue, power);
	} else if (visitor == COMETS) {
		p = falling_star(id, UV, hue, power);
	} else {
		bool calf = whale_pair && id < 19.0;
		patch_id = mod(id, 19.0);
		p = whale(patch_id, UV, calf, hue, power);
	}
	float wave = sin(PI * output_pulse) * exp(-abs(length(p) * 1.7 - 1.0 + output_pulse) * 9.5);
	pigment = mix(hue, vec3(1.0, 0.63, 0.21), wave * 0.66);
	intensity = power * presence * (0.81 + 0.19 * energy + 0.61 * wave);
	float close = closing();
	p = turn(1.92 * close) * p * (1.0 - close);
	float local = smoothstep(0.71, 0.98, framing.z);
	vec2 position = p * mix(0.857, 1.0, local) + origin * local;
	VERTEX = (visitor == WHALE ? p : position) * span;
}

void fragment() {
	vec3 light;
	if (visitor == BUTTERFLIES) {
		light = swarm_light(UV, pigment);
	} else if (visitor == SHOAL) {
		light = shoal_light(UV, pigment);
	} else if (visitor == LANTERNS) {
		light = lantern_light(UV, pigment);
	} else if (visitor == CRANES) {
		light = crane_light(patch_id, UV, pigment);
	} else if (visitor == COMETS) {
		light = falling_star_light(patch_id, UV, pigment);
	} else {
		light = whale_light(patch_id, UV, pigment);
	}
	// Only broad bodies occlude the light behind them. Zero alpha here
	// lets the thinner details add their radiance without erasing the sky.
	float shade = visitor == BUTTERFLIES ? 0.58 : 0.0;
	if (visitor == WHALE && patch_id < 5.5) {
		shade = (patch_id < 0.5 ? 0.87 : 0.39) * (1.0 - smoothstep(0.89, 1.0, abs(2.0 * UV.y - 1.0)));
	}
	COLOR = vec4(light * intensity, shade * min(presence, 3.0 * intensity));
}
