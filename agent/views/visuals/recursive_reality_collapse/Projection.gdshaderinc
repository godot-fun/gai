// Both the glass and its flying chips use these exact two intersections.
// MirrorStack packs three inverse rows per pane. The final components
// contain the half-height, aspect and unwrapped layer coordinate.
uniform vec4 planes[48];
uniform vec4 facets[16]; // rear face displacement in local coordinates, opacity
uniform int plane_count;
uniform int first;

struct Pane {
	vec2 pos;
	float gap;
	float rear;
	float size;
	float aspect;
	float layer;
	float opacity;
	int slot;
};

float pane_gap(vec2 p, float aspect, float chamfer) {
	vec2 edge = (abs(p) - 1.0) * vec2(aspect, 1.0);
	return max(max(edge.x, edge.y), (edge.x + edge.y + chamfer) * 0.707107);
}

// The separation sweeps diagonally from the lifted corner. A short
// cylindrical bend flattens as the window settles into a rigid plate.
float separation(vec2 p) {
	float diagonal = 0.5 + 0.335 * p.x - 0.165 * p.y + 0.051 * (p.y * p.y - 1.0);
	return diagonal - 1.095 + 1.33 * smoothstep(0.108, 0.78, timing.x);
}

Pane intersect_pane(int i, vec2 point) {
	vec4 x = planes[3 * i];
	vec4 y = planes[3 * i + 1];
	vec4 z = planes[3 * i + 2];
	vec4 slab = facets[i];
	vec3 ray = vec3(point, 1.0);
	float w = max(dot(ray, z.xyz), 0.01);
	vec2 p = vec2(dot(ray, x.xyz), dot(ray, y.xyz)) / w;
	if (i == 1 && stage.x < 1.0) {
		float curl = min(1.3, max(0.0, separation(p)));
		p += vec2(0.137 / y.w, -0.069) * sq(curl) * sin(PI * stage.x);
	}
	float face = pane_gap(p, y.w, 0.056 * stage.x);
	vec2 back = p * (1.0 + slab.z) - slab.xy;
	float rear = pane_gap(back, y.w, 0.056 * stage.x) / (1.0 + slab.z);
	return Pane(p, face * x.w * w, rear * x.w * w, x.w * w, y.w, z.w, slab.w, i);
}

// Forward project a point on a moving rim. Used only in the chip vertex stage.
vec2 on_glass(int i, vec2 position) {
	mat3 rows = mat3(planes[3 * i].xyz, planes[3 * i + 1].xyz, planes[3 * i + 2].xyz);
	vec3 projected = vec3(position, 1.0) * inverse(rows);
	return projected.xy / max(0.00001, projected.z);
}
