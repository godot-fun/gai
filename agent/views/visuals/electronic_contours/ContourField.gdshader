shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 extent;
uniform int region_count;
uniform vec4 bounds[32];
uniform vec4 curves[32];
uniform vec4 clips[32];

void fragment() {
	vec2 px = UV * extent;
	float nearest = 63.75;
	float region = 0.0;
	for (int i = 0; i < region_count; i++) {
		vec4 clip = clips[i];
		vec2 gap = min(px - clip.xy, clip.zw - px);
		if (min(gap.x, gap.y) < 0.0) {
			continue;
		}
		vec4 box = bounds[i];
		vec2 q = abs(px - box.xy) - box.zw;
		float d = abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - curves[i].x);
		if (d < nearest) {
			nearest = d;
			region = float(i + 1);
		}
	}
	// Quarter-pixel distances and one-based path IDs fit in two 8-bit channels.
	COLOR = vec4(nearest * (4.0 / 255.0), region / 255.0, 0.0, 1.0);
}
