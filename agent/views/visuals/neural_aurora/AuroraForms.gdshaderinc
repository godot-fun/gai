// The dust and the illuminated skin are sampled on exactly the same surfaces.
// X follows a limb or midrib, Y follows its cross section.
vec2 bezier(vec2 a, vec2 b, vec2 c, vec2 d, float u) {
	float v = 1.0 - u;
	return v * v * (v * a + 3.0 * u * b) + u * u * (3.0 * v * c + u * d);
}

float line(float y, float width) {
	float w = max(width, fwidth(y));
	return exp(-abs(y) / w) * width / w;
}

#include "res://agent/views/visuals/neural_aurora/AuroraButterfly.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraLotus.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraKoi.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraMedusa.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraTree.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraRings.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraPhoenix.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraDragon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraHorizon.gdshaderinc"

vec3 surface(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	if (int(cue.x) == BUTTERFLY) {
		return butterfly(cue, part, uv, hue, power);
	}
	if (int(cue.x) == KOI) {
		return koi(cue, part, uv, hue, power);
	}
	if (int(cue.x) == MEDUSA) {
		return medusa(cue, part, uv, hue, power);
	}
	if (int(cue.x) == TREE) {
		return blossom_tree(cue, part, uv, hue, power);
	}
	if (int(cue.x) == PLANET) {
		return rings(cue, part, uv, hue, power);
	}
	if (int(cue.x) == PHOENIX) {
		return phoenix(cue, part, uv, hue, power);
	}
	if (int(cue.x) == DRAGON) {
		return dragon(cue, part, uv, hue, power);
	}
	if (int(cue.x) == HORIZON) {
		return horizon(cue, part, uv, hue, power);
	}
	return lotus(cue, part, uv, hue, power);
}

vec3 illumination(vec4 cue, float part, vec2 uv, vec3 hue) {
	if (int(cue.x) == BUTTERFLY) {
		return butterfly_light(part, uv, hue);
	}
	if (int(cue.x) == KOI) {
		return koi_light(part, uv, hue);
	}
	if (int(cue.x) == MEDUSA) {
		return medusa_light(part, uv, hue);
	}
	if (int(cue.x) == TREE) {
		return blossom_tree_light(part, uv, hue);
	}
	if (int(cue.x) == PLANET) {
		return rings_light(part, uv, hue);
	}
	if (int(cue.x) == PHOENIX) {
		return phoenix_light(part, uv, hue);
	}
	if (int(cue.x) == DRAGON) {
		return dragon_light(part, uv, hue);
	}
	if (int(cue.x) == HORIZON) {
		return horizon_light(part, uv, hue);
	}
	return lotus_light(part, uv, hue);
}

// A pulse propagates out from the glass, irrespective of patch topology.
void illuminate(vec2 point, inout vec3 hue, inout float power) {
	float radius = length(point) * 1.7;
	float wave = sin(PI * output_pulse) * exp(-abs(radius - 1.0 + output_pulse) * 9.5);
	float echo = sin(PI * success_pulse) * exp(-abs(radius - success_pulse) * 6.8);
	float shock = failure_pulse * sin(PI * failure_progress) * exp(-abs(radius - failure_progress) * 9.6);
	hue = mix(hue, vec3(1.0, 0.62, 0.17), wave * 0.91);
	hue = mix(hue, success_color.rgb, echo);
	hue = mix(hue, error_color.rgb, shock);
	power *= (0.61 + 0.39 * energy + 1.41 * wave + echo + shock);
}

vec2 dissolve(vec2 point, float u, float travel) {
	float q = travel * abs(travel);
	if (gesture == WHIRL) {
		return turn(4.72 * q * (1.23 - 0.76 * u)) * point * (1.0 - 0.71 * abs(q));
	}
	if (gesture == RUSH) {
		return turn(0.68 * q) * point * (1.0 + abs(q) * (0.67 + 0.76 * u));
	}
	if (gesture == ORRERY || gesture == SNOWFLAKE) {
		return turn(3.74 * q * u) * point * (1.0 - 1.62 * abs(q));
	}
	return turn(-1.97 * q * (0.73 + u)) * point * vec2(1.0 + 0.42 * abs(q), 1.0 - 0.72 * abs(q));
}

float skin_visibility(float u, float travel) {
	if (gesture != WHIRL) {
		return 1.0 - smoothstep(0.053 + 0.15 * u, 0.366 + 0.131 * u, abs(travel));
	}
	float front = 0.22 * u;
	return 1.0 - smoothstep(0.065 + front, 0.517 + front, abs(travel));
}

vec2 fold_away(vec2 p, float collapse) {
	return turn(3.3 * collapse * (1.0 - 0.91 * length(p))) * p * (1.0 - collapse);
}
