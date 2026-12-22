shader_type spatial;
render_mode unshaded;

// The dark sleeve is visible in the recess behind the two moving races.
varying float height;

void vertex() {
	height = abs(UV.y - 0.5);
}

void fragment() {
	vec3 r = reflect(-VIEW, normalize(NORMAL));
	float key = 1.0 - smoothstep(0.018, 0.23, abs(r.x - 0.38 * r.y + 0.29));
	vec3 steel = vec3(0.069, 0.088, 0.121) * (0.51 + 1.12 * key);
	float return_light = smoothstep(0.15, 0.32, height);
	ALBEDO = steel + vec3(0.143, 0.078, 0.03) * return_light;
}
