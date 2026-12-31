shader_type canvas_item;
render_mode unshaded;

// Project the double-resolution glyph quads onto the ceramic insert.
// Match LensPose.project so the digits cannot slide off the plate.
uniform vec3 projection = vec3(0.0, 0.0, 24.0);
uniform vec2 middle;
uniform float diameter = 1.0;
const float DIAL_RADIUS = 0.958;

vec2 project_mark(vec2 p) {
	float nz = sqrt(1.0 - dot(projection.xy, projection.xy));
	float depth = dot(p, projection.xy);
	vec2 plane = p - projection.xy * (depth / (1.0 + nz));
	return plane / (1.0 + depth / projection.z);
}

void vertex() {
	vec2 label = (VERTEX - middle) / diameter;
	float angle = label.x / DIAL_RADIUS;
	vec2 point = (DIAL_RADIUS + label.y) * vec2(sin(angle), cos(angle));
	vec2 offset = project_mark(point) - project_mark(vec2(0.0, DIAL_RADIUS));
	VERTEX = middle + diameter * offset;
	COLOR.rgb *= 0.946 - 0.88 * label.y - 0.21 * label.x;
}
