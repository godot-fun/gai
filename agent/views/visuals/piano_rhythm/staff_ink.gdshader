shader_type canvas_item;
render_mode unshaded;

#include "staff.gdshaderinc"

// Each glyph has one rigid coordinate frame. Only its anchor rides the wave.
// x is the starting lane, y is the signed staff step and z is the birth time.
instance uniform vec3 placement = vec3(0.067, 0.0, -1.0);

instance uniform float release = -1.0;
uniform float drift;
uniform float lifetime;
varying float warmth;

void vertex() {
	bool clef = placement.z < 0.0;
	float age = clock - placement.z;
	float u = placement.x + (clef ? 0.0 : age * drift);
	Staff staff = staff_at(u);
	float pitch = placement.y * 0.5;
	float size = min(unit, span.y / 335.0);
	float scale = clef ? size * 1.05 : min(0.84 * size, staff.space / 13.8);
	vec2 local = VERTEX + vec2(0.0, pitch * 14.0);
	warmth = clef ? (0.46 + 0.54 * sin(0.062 * local.y - clock * 1.72 + 0.06 * local.x)) : 0.0;
	VERTEX = local * scale + vec2(u * span.x, staff.y - pitch * staff.space);
	float limit = 0.63 - 0.79 * resolve - abs(u - 0.5);
	float alpha = smoothstep(0.28, 0.85, clock) * smoothstep(0.0, 0.15, limit) * (1.0 - resolve);
	if (!clef) {
		alpha *= smoothstep(0.09, 0.4, age) * (1.0 - smoothstep(0.96, lifetime, age));
		if (release >= 0.0) {
			alpha *= 1.0 - smoothstep(0.0, 0.20, clock - release);
		}
		alpha *= smoothstep(0.087, 0.124, u) * (1.0 - smoothstep(0.96, 1.0, u));
	}
	COLOR.a *= alpha;
}

void fragment() {
	vec3 metal = daylight ? vec3(0.91, 0.60, 0.21) : vec3(1.0, 0.976, 0.80);
	COLOR.rgb = mix(COLOR.rgb, metal, warmth * 0.81);
}
