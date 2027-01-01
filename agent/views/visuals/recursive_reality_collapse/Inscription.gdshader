shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"

// Each caption erodes along its own baseline. The released particles use
// these same coordinates and times in the splinter vertex shader.
void fragment() {
	vec2 p = SCREEN_UV * extent;
	int slot = captions[2].w > 0.0 && distance(p, captions[2].xy) < distance(p, captions[0].xy) ? 2 : 0;
	vec4 info = captions[slot];
	vec2 axis = captions[slot + 1].xy;
	float u = dot(p - info.xy, axis) / max(1.0, dot(axis, axis)) * 0.5 + 0.5;
	float noise = fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.55);
	float erosion = info.z - u * 0.20 + 0.048 * (noise - 0.5);
	float glow = exp2(-sq((erosion - 0.583) * 22.0));
	COLOR.rgb = mix(COLOR.rgb, night ? vec3(1.0) : indigo.rgb, 0.61 * glow);
	COLOR.a *= (1.0 - smoothstep(0.55, 0.696, erosion)) * free_space(p, SCREEN_UV, protected_ui(SCREEN_UV));
}
