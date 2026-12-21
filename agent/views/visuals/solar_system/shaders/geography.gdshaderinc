// Equirectangular maps shared with Earth Dispatch. Compute mip level from the spherical
// footprint instead of differencing longitude across the date line.
vec2 earth_coordinates(vec3 direction) {
	float latitude = asin(clamp(direction.y, -1.0, 1.0));
	float longitude = atan(direction.x, direction.z + 0.000001);
	return vec2(0.5 + longitude / TAU, clamp(0.5 - latitude / PI, 0.008, 0.992));
}

float earth_lod(vec3 direction) {
	float angular = max(length(dFdx(direction)), length(dFdy(direction)));
	float polar = max(0.21, length(direction.xz));
	return clamp(log2(max(1.0, angular * 2048.0 / (TAU * polar))), 0.0, 6.0);
}

// The free cloud shell and the ground shadow must advect at the same latitude and speed.
const float CLOUD_RADIUS = 1.011;

float weather_density(sampler2D field, vec3 direction, float advection, float lod) {
	vec2 uv = earth_coordinates(direction);
	uv.x += advection + 0.014 * sin(12.0 * direction.y + advection * TAU);
	float cap = exp2(lod) / 1024.0;
	uv.y = clamp(uv.y, cap, 1.0 - cap);
	return mix(0.33, textureLod(field, uv, lod).r, smoothstep(0.02, 0.15, length(direction.xz)));
}
