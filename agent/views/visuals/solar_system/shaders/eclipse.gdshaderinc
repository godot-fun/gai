// World-space spherical blockers for a host planet or its satellites.
// Use a small effective angular radius to preserve penumbrae at the compressed scene scale.
uniform int occluder_count = 0;
uniform vec4 occluders[4];

float stellar_visibility(vec3 point, float incidence) {
	float visibility = 1.0;
	vec3 ray = normalize(-point);
	float footprint = length(fwidth(point)) * 0.32;
	for (int i = 0; i < 4; i++) {
		if (i >= occluder_count) {
			break;
		}
		vec3 offset = occluders[i].xyz - point;
		float distance_along_ray = dot(ray, offset);
		if (distance_along_ray > 0.0 && distance_along_ray < length(point)) {
			float separation = length(offset - ray * distance_along_ray);
			float radius = occluders[i].w;
			float blur = max(footprint, 0.028 * distance_along_ray);
			visibility *= smoothstep(radius - blur, radius + blur, separation);
		}
	}
	// The ray can intersect a moon beyond the night side of the sphere. The local
	// horizon already blocks direct sunlight there, so leave the ambient fill intact.
	return mix(1.0, visibility, smoothstep(-0.06, 0.18, incidence));
}
