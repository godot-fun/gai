#include "res://agent/views/visuals/black_rubiks_cube/StudioRig.gdshaderinc"

float stripe(float d, float width) {
	return 1.0 - smoothstep(width * 0.53, width, abs(d));
}

// Both the thrust bearings and rod ends see the same finite-distance
// studio cards. Each material then resolves its own surrounding races.
vec3 chromium(vec3 ray, vec3 world, out float skylight, out float key) {
	vec3 r = normalize(ray + 0.275 * world + vec3(light_shift, 0.0));
	skylight = smoothstep(-0.28, 0.33, r.y - 0.34 * r.x);
	key = smoothstep(0.862, 0.981, dot(r, normalize(vec3(-0.46, 0.61, 0.43))));
	float deck = r.y + 0.32 * r.x - 0.48;
	float card = stripe(deck, 0.163) * smoothstep(-0.78, 0.68, r.x);
	float kicker = stripe(r.x + 0.58 * r.y - 0.77, 0.099) * smoothstep(-0.48, 0.55, r.y);
	vec3 color = vec3(0.067, 0.085, 0.117) + vec3(0.213, 0.264, 0.334) * skylight;
	color += vec3(0.91, 0.96, 1.) * (0.53 * key + 0.49 * card + 0.43 * kicker);
	color += vec3(0.19, 0.255, 0.36) * stripe(r.x - 0.37 * r.y + 0.59, 0.24);
	float door = r.x - r.y * 0.72 + 0.044;
	color *= 1.0 - 0.72 * stripe(door - 0.058, 0.125);
	color += vec3(0.87, 0.902, 1.0) * 0.54 * stripe(door + 0.11, 0.042);
	color += vec3(0.4, 0.267, 0.146) * stripe(r.x + r.y * 0.32 + 0.47, 0.103);
	color += vec3(0.45, 0.52, 0.61) * stripe(deck + 0.191, 0.016) * skylight;
	color = mix(color, studio_return(ray, world, 0.18, color), 0.72);
	float peak = max(max(color.r, color.g), color.b);
	return color / (1.0 + 1.04 * max(peak - 0.634, 0.0));
}
