shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"

const vec3 GOLD = vec3(1.0, 0.549, 0.119);
const vec3 JADE = vec3(0.031, 0.921, 0.468);
const vec3 AZURE = vec3(0.019, 0.289, 1.0);
const vec3 OPAL = vec3(0.74, 0.96, 1.0);

varying flat int piece;
varying flat vec2 traits;
varying vec3 paint;
varying float strength;

float quill(float delta, float width) {
	return filament(delta, width, max(0.00001, fwidth(delta)));
}

vec2 cubic(vec2 a, vec2 b, vec2 c, vec2 d, float t) {
	float s = 1.0 - t;
	return s * s * (s * a + 3.0 * t * b) + t * t * (3.0 * s * c + t * d);
}

vec2 ribbon(vec2 a, vec2 b, vec2 c, vec2 d, float u, float width) {
	vec2 p = cubic(a, b, c, d, u);
	vec2 tangent = cubic(a, b, c, d, u + 0.01) - p;
	vec2 n = vec2(-tangent.y, tangent.x) / max(length(tangent), 0.000001);
	return p + n * width;
}

float petal_edge(float u) {
	return max(0.0, sin(PI * u));
}

float growth(float lag) {
	return smoothstep(-0.17 + lag, 0.326 + lag, voyage.y);
}

#include "res://agent/views/visuals/neural_aurora/AuroraPeacock.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraStag.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraManta.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraCorolla.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraNautilus.gdshaderinc"

void vertex() {
	int id = INSTANCE_ID;
	piece = id;
	vec2 st = vec2(UV.x, UV.y * 2.0 - 1.0);
	vec2 pos;
	vec2 tag = vec2(0.0);
	vec3 hue = vec3(0.0);
	float power = 1.0;
	if (subject == PEACOCK) {
		pos = peacock(id, st, tag, hue, power);
	} else if (subject == STAG) {
		pos = stag(id, st, tag, hue, power);
	} else if (subject == MANTA) {
		pos = manta(id, st, tag, hue, power);
	} else if (subject == LILIUM) {
		pos = corolla(id, st, tag, hue, power);
	} else if (subject == NAUTILUS) {
		pos = nautilus(id, st, tag, hue, power);
	} else {
		pos = vec2(0.0);
	}
	traits = tag;
	paint = hue;
	strength = power;
	pos.x *= mirror_x();
	vec2 projected = pos * framing.z + framing.xy;
	if (subject == STAG) {
		projected.y += (1.0 - framing.z) * shoreline();
	}
	VERTEX = projected * span;
}

void fragment() {
	vec2 st = vec2(UV.x, UV.y * 2.0 - 1.0);
	vec4 light = vec4(0.0);
	if (subject == PEACOCK) {
		light = plumage(piece, st, traits, paint);
	} else if (subject == STAG) {
		light = stag_glass(piece, st, traits, paint);
	} else if (subject == MANTA) {
		light = manta_light(piece, st, traits, paint);
	} else if (subject == LILIUM) {
		light = silk_petal(piece, st, traits, paint);
	} else if (subject == NAUTILUS) {
		light = nacre(piece, st, traits, paint);
	}
	COLOR = vec4(radiance(light.rgb * strength, FRAGCOORD.xy), light.a * clamp(strength, 0.0, 1.0));
}
