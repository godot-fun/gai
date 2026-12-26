// SessionSidebarTheme supplies this palette when the theme changes.
uniform bool night;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform vec4 starlight : source_color;
uniform vec4 star_core : source_color;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
