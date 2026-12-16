shader_type canvas_item;
render_mode unshaded;

#include "staff.gdshaderinc"

varying float flare;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float u = fract(seed.x + motion * (0.012 + 0.036 * seed.y));
	u = mix(u, 0.5, smoothstep(0.12 * seed.z, 0.97, resolve));
	Staff staff = staff_at(u);
	float phase = seed.z * TAU + motion * (1.6 + seed.y);
	float side = 2.0 * seed.y - 1.0;
	float y = mix(staff.y, staff.counterpoint, step(0.41, seed.w));
	float depth = seed.w < 0.10 ? 115.0 : 32.0;
	y += unit * (1.0 - resolve) * (side * depth + sin(phase + u * 17.0) * (7.0 + seed.w * 13.0));
	float bright = pow(0.5 + 0.5 * sin(phase * 1.47), 4.0);
	flare = smoothstep(0.945, 1.0, seed.z) * bright;
	float width = (3.1 + 6.1 * seed.w + 19.0 * flare) * unit + 2.0;
	float mist = 1.0 - smoothstep(0.0, 0.075, seed.w);
	width *= 1.0 + mist * 2.2;
	VERTEX = VERTEX * width + vec2(u * span.x, y);
	float opacity = (0.32 + 0.59 * bright + 0.54 * staff.energy) * (1.0 - mist * 0.79);
	opacity *= smoothstep(0.0, 0.57, clock - abs(u - 0.5) * 0.4) * smoothstep(0.0, unit * 40.0, y);
	opacity *= smoothstep(0.0, 0.025, min(u, 1.0 - u));
	vec3 color = seed.w > 0.41 ? gold : spectrum(u);
	if (!daylight) {
		color = mix(color, vec3(1.0), 0.48 * bright);
	}
	color = mix(color, finale, resolve);
	opacity *= 1.0 - smoothstep(0.45, 0.96, resolve);
	COLOR = vec4(color, COLOR.a * opacity * (daylight ? 1.43 : 1.0));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r2 = dot(p, p);
	float spark = exp2(-r2 * 32.0) + 0.14 * exp2(-r2 * 4.2);
	vec2 star = abs(p);
	spark += flare * 0.9 * exp2(-24.0 * min(star.x, star.y) - 3.4 * max(star.x, star.y));
	COLOR.a *= spark;
}
