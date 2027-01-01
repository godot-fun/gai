// A common water column for the ceiling, creatures and distant reef.
// Colour and contrast both decay with the length of water traversed.
uniform float dive_time;
uniform vec3 visitor;

vec3 sea_random(float seed) {
	vec3 p = fract(seed * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 31.32);
	return fract((p.xxy + p.yzz) * p.zyx);
}

vec3 ocean_light() {
	return day ? vec3(1.0, 0.94, 0.67) : vec3(0.43, 0.985, 1.0);
}

vec3 ocean_haze(float altitude) {
	vec3 deep = day ? vec3(0.023, 0.18, 0.36) : vec3(0.004, 0.013, 0.087);
	vec3 shallow = day ? vec3(0.098, 0.71, 0.79) : vec3(0.012, 0.26, 0.49);
	return mix(deep, shallow, smoothstep(-0.78, 0.74, altitude));
}

vec3 through_water(vec3 tint, vec3 ray) {
	float d = max(length(ray) - 4.0, 0.0);
	vec3 fog = ocean_haze(ray.y / max(0.001, length(ray)));
	vec3 transmission = exp(-vec3(0.046, 0.026, 0.023) * d);
	return mix(fog, tint, transmission);
}

// Rocks and fan corals sample the same floor at the base of each trunk.
float bed(vec2 plane) {
	float crag = textureLod(grain, plane * 0.006, 0.0).r;
	float ridge = textureLod(grain, plane * 0.019, 0.0).r;
	float rock = textureLod(grain, plane * 0.049, 0.0).r;
	float height = (crag - 0.47) * 6.0 + (ridge - 0.48) * 2.6 + (rock - 0.50) * 1.19;
	float wall = smoothstep(9.0, 39.0, abs(plane.x));
	return -13.3 + 0.17 * plane.y + wall * 7.6 + height * (0.63 + 0.99 * wall);
}

float tide_light(vec3 p) {
	float sweep = (dive_time - 8.9) * 19.0 + 42.0;
	float d = (length(p.xz) - sweep) / 9.5;
	return exp(-d * d);
}
