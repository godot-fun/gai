shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Each row of the shared plane is one world-space sample. Expand across the path in screen
// pixels, retaining projected depth so the ribbon disappears behind a planet during capture.
const int POINT_COUNT = 25;
uniform vec3 points[POINT_COUNT];
uniform vec4 tint : source_color;

vec4 project_sample(vec3 point, mat4 view_projection) {
	return view_projection * vec4(point, 1.0);
}

void vertex() {
	int i = int(round(UV.y * float(POINT_COUNT - 1)));
	mat4 vp = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 head = project_sample(points[max(i - 1, 0)], vp);
	vec4 tail = project_sample(points[min(i + 1, POINT_COUNT - 1)], vp);
	vec4 clip = project_sample(points[i], vp);
	vec2 tangent = (head.xy / head.w - tail.xy / tail.w) * VIEWPORT_SIZE;
	vec2 side = vec2(-tangent.y, tangent.x) / max(length(tangent), 0.001);
	float width = (1.0 - UV.y * 0.75) * max(5.0, VIEWPORT_SIZE.y * 0.008);
	clip.xy += side * (UV.x * 2.0 - 1.0) * width * clip.w * 2.0 / VIEWPORT_SIZE;
	POSITION = clip;
}

void fragment() {
	float edge = abs(2.0 * UV.x - 1.0);
	float core = exp(-edge * edge * 55.0);
	float light = 0.31 * exp(-edge * edge * 4.2) + 0.69 * core;
	ALBEDO = mix(tint.rgb, vec3(1.0), core * (1.0 - UV.y) * 0.87);
	ALPHA = light * pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.5);
}
