shader_type canvas_item;

#include "ThermalShade.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D plate_tex : repeat_disable, filter_linear;
uniform float strength = 0.0;

// Add back the original syntax colors without changing the calibrated luminance.
float gamut_limit(vec3 base, vec3 chroma) {
	vec3 room = mix(base, vec3(1.0) - base, step(vec3(0.0), chroma));
	vec3 scale = room / max(abs(chroma), vec3(0.0001));
	return min(1.0, min(scale.x, min(scale.y, scale.z)));
}

void fragment() {
	vec3 source = texture(screen_texture, SCREEN_UV).rgb;
	vec4 plate = texture(plate_tex, SCREEN_UV);
	float y = dot(source, LUMA);
	float ink = coverage(y);
	vec3 thermal = mix(isotherms(plate), ink_color(plate.a), ink);
	vec3 chroma = (source - y) * mix(0.23, 1.04, smoothstep(0.08, 0.48, ink));
	float edge = 4.0 * ink * (1.0 - ink) * smoothstep(0.18, 0.57, plate.a);
	vec3 fire = daylight ? vec3(0.11, -0.08, 0.012) : vec3(0.21, -0.045, -0.32);
	chroma += edge * (fire - dot(fire, LUMA)) * (1.0 - smoothstep(0.02, 0.18, length(chroma)));
	thermal += chroma * gamut_limit(thermal, chroma);
	// Fixed-pattern sensor grain also dithers the darkest gradients.
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00583)))) - 0.5;
	COLOR.rgb = thermal + grain * (0.011 - 0.007 * ink) * (1.0 - smoothstep(0.53, 0.88, plate.a));
	COLOR.a *= strength;
}
