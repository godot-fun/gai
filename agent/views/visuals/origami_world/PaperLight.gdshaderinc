#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform float fold_amount;
uniform float fold_phase;
uniform float charge;
uniform mat3 orientation;
uniform vec4 camera;
uniform bool day;
uniform vec4 accent : source_color;
uniform vec4 bounce : source_color;

float lobe(float d) {
	return 1.0 / (1.0 + d * d);
}

vec3 paper_light(vec2 p) {
	vec3 ice = mix(accent.rgb, vec3(0.2, 0.92, 1.0), 0.65);
	vec3 iris = mix(bounce.rgb, vec3(0.84, 0.33, 1.0), 0.65);
	return mix(ice, iris, smoothstep(-0.48, 0.48, p.x));
}

vec3 studio_light(vec2 p, float aspect, vec3 light, float blur, float edge, vec2 frag) {
	vec2 spot = p / vec2(aspect, 1.0);
	float ambient = exp2(-dot(spot, spot) * 6.8);
	float floor_y = (spot.y - 0.37) * 7.0;
	float pool = exp2(-floor_y * floor_y - abs(spot.x) * 2.2);
	vec3 color = vec3(0.017, 0.024, 0.055) + light * (ambient * 0.35 + pool * 0.27);
	if (day) { color = vec3(0.75, 0.79, 0.89) + light * ambient * 0.16; }
	color *= 1.0 - exp2(-blur * blur * 65.0) * (day ? 0.32 : 0.84);
	if (!day) {
		float glow = 0.065 * lobe(edge / 0.047) + 0.14 * lobe(edge / 0.011);
		color += fold_amount * light * (glow + 0.38 * lobe(edge / 0.0018));
	} else {
		color *= 1.0 - 0.21 * fold_amount * lobe(edge / 0.0025);
	}
	float dither = fract(52.982 * fract(dot(frag, vec2(0.06711, 0.00584)))) - 0.5;
	return color + dither * 0.009;
}
