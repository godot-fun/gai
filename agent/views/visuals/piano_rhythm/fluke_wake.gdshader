shader_type canvas_item;
render_mode unshaded;

#include "nocturne.gdshaderinc"
#include "whale_pose.gdshaderinc"

uniform vec3 whale;
uniform vec2 span;
uniform float horizon;
varying vec2 line;
varying float voice;
varying float wake_side;
varying float waterline;

// Each point along a wake samples an earlier pose. Taper the displacement
// along x so even a fast stroke cannot turn the strip inside out.
void vertex() {
	float side = INSTANCE_ID == 0 ? 1.0 : -1.0;
	float t = UV.x;
	float beat = stroke_at(motion - 2.87 * t);
	vec3 tip = swim(fluke(1.0, vec2(1.0, 0.0), side, beat), beat);
	vec2 pos = whale.xy + tip.xy * vec2(1.0, -1.0) * whale.z;
	float turn = t * 9.8 - motion * 1.24 + 1.5 * side;
	pos.x -= t * min(span.x * 0.39, whale.z * 0.93);
	pos.y += whale.z * (0.093 * sin(turn) - 0.087 * side) * (1.0 - exp(-5.0 * t));
	pos.y = mix(pos.y, span.y * (0.45 + 0.081 * sin(turn)), smoothstep(0.04, 1.0, t));
	line = vec2(t, (UV.y - 0.5) * 0.27);
	voice = resonance(pos.x / span.x, 0.19);
	wake_side = side;
	pos.y += line.y * whale.z;
	waterline = horizon - pos.y / span.y;
	VERTEX = pos;
}

void fragment() {
	float t = line.x;
	float width = 0.003 + 0.054 * smoothstep(0.0, 0.64, t);
	float speed = 0.22 * motion;
	float phase = 14.7 * (t - speed) + wake_side * 2.62;
	float curl = 0.32 * sin(phase) * smoothstep(0.0, 0.11, t);
	float y = line.y / width;
	float k = y - curl;
	float turn = k * (3.85 + 0.66 * cos(phase)) + 0.21 * sin(phase + k * 5.6);
	float aa = max(fwidth(turn), 0.001);
	float wire = bell((fract(turn) - 0.5) * 1.62 / aa) * (1.0 - smoothstep(0.38, 0.97, aa));
	float core = y - 0.77 * sin(10.1 * t - 1.64 * motion) * smoothstep(0.0, 0.14, t);
	float sparkle = noise_at(vec2((t - speed) * 186.0, k * 17.5 + 0.39 * motion));
	float eddy = bell(core / max(0.011, fwidth(core))) + 0.24 * bell(core * 5.0);
	float light = (0.43 * wire + 0.12) * bell(k * 1.06) * (0.40 + sparkle);
	float dust = smoothstep(0.77, 0.98, sparkle) * bell(y * 0.95) * smoothstep(0.055, 0.21, t);
	float alpha = 0.61 * eddy + light * (0.82 + voice) + dust;
	alpha *= smoothstep(0.0, 0.021, t) * (1.0 - smoothstep(0.73, 1.0, abs(line.y) / 0.135));
	alpha *= (1.0 - smoothstep(0.21, 1.0, t)) * smoothstep(0.0, 0.066, waterline);
	alpha *= smoothstep(0.49, 1.54, clock - 0.55 * t) * (1.0 - smoothstep(0.01, 0.42, resolve));
	vec3 ice = daylight ? lagoon : mix(vec3(0.28, 0.66, 1.0), lagoon, 0.25);
	vec3 tint = mix(ice, amber, 0.51 + 0.41 * cos(phase * 0.52 + k * 0.83));
	if (!daylight) {
		tint = mix(tint, vec3(1.0, 0.97, 0.89), min(0.85, 0.42 * eddy + 0.54 * dust + 0.22 * voice));
	}
	COLOR = vec4(tint, min(1.0, alpha * (daylight ? 1.13 : 0.90)));
}
