shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "LatticeSurface.gdshaderinc"

// Layout of the three tiles: caster towards the key light, nearest fabric
// towards the eye, and farthest fabric towards the eye. Reversing the depth
// comparison for the last tile measures the span of a stack of folds.
uniform int view_index;
varying vec3 point;
varying float layer;
varying float row;
varying float local_x;

void vertex() {
	layer = float(INSTANCE_ID / 2);
	row = panel_row(UV.y, INSTANCE_ID);
	vec3 p = fabric(UV.x, row, INSTANCE_ID / 2);
	vec2 ignored;
	vec2 pos = project(p, ignored);
	point = bent_position(pos, p.z);
	vec2 uv = view_index == 0 ? shadow_uv(point) : pos / resolution;
	local_x = uv.x;
	uv.x = (uv.x + float(view_index)) / 3.0;
	POSITION = clip_point(uv, view_index == 2 ? -p.z : p.z);
}

void fragment() {
	float coverage = hem(UV.x, layer) * write_on(UV.x) * (1.0 - unravel(UV.x));
	if (view_index == 0) {
		// A lifted translucent edge casts less shadow than a steep fold.
		vec3 face_area = cross(dFdx(point), dFdy(point));
		vec3 normal = normalize(face_area);
		vec2 dx = dFdx(UV);
		vec2 dy = dFdy(UV);
		float area = length(face_area) / max(0.0000000001, abs(dx.x * dy.y - dx.y * dy.x));
		float facing = abs(dot(normal, normalize(vec3(LIGHT_SLOPE, 1.0))));
		float edge = sheer_edge(row, layer);
		float opacity = silk_opacity(edge, facing, stretch_density(area));
		float scatter = mix(0.31, 0.098, edge * edge);
		coverage *= mix(scatter, 1.0, opacity);
	}
	if (coverage < 0.01 || local_x < 0.0 || local_x >= 1.0) {
		discard;
	}
	ALBEDO = vec3(0.5 + DEPTH_SCALE * point.z, coverage, row * 0.5 + 0.5);
}
