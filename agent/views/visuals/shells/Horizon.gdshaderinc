#include "LightBending.gdshaderinc"
#include "AccretionDisk.gdshaderinc"
#include "DiskAtmosphere.gdshaderinc"

// A broken lane of distant, ionized gas. Its direction, color and
// dust knots are fixed in the same celestial frame as the stars.
vec3 deep_sky(vec3 sky, vec3 offset) {
	vec3 axis = normalize(vec3(0.27, 0.94, -0.21));
	vec3 q = sky * 3.8 + offset;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.12 + 1.37 * a) - 0.5;
	float c = cloud_sample(q.yzx * 5.1 + 1.14 * a + 1.65 * b) - 0.5;
	float d = cloud_sample(q * 13.41 + 1.37 * b + 1.81 * c) - 0.5;
	float e = cloud_sample(q.zxy * 35.34 + 1.69 * c + 2.13 * d) - 0.5;
	float f = a + 0.57 * b + 0.29 * c + 0.154 * d + 0.076 * e;
	float y = dot(sky, axis) + 0.22 * f;
	float band = 0.17 * bell(y * 2.4) + 0.77 * bell(y * 7.3) + 0.37 * bell((y + 0.14) * 18.0);
	float haze = smoothstep(-0.45, 0.52, f - 0.44 * d);
	float gaps = smoothstep(-0.56, 0.37, f - c * 0.59);
	float silk = bell((f + 0.19 * d - 0.064) * 17.2);
	vec3 tint = mix(vec3(0.029, 0.093, 0.28), vec3(0.29, 0.073, 0.24), smoothstep(-0.64, 0.49, sky.x + f));
	vec3 light = tint * (0.096 + band) * gaps * (0.28 + 0.59 * haze + 0.19 * silk);
	light += vec3(0.079, 0.24, 0.49) * bell((y - 0.13) * 12.1) * haze * haze * (0.14 + 0.48 * silk);
	return light * 1.62 + vec3(0.0036, 0.008, 0.024) * (0.42 + haze);
}

vec4 disk_and_sky(LightRay path, vec3 sight, vec3 offset, float pixel) {
	float visible = escape_fraction(path, 0.81 * pixel);
	vec3 sky = vec3(0.0);
	if (visible > 0.0) {
		vec3 direction = mix(source_direction(path), sight, smoothstep(0.65 * MAX_IMPACT, MAX_IMPACT, path.impact));
		sky = deep_sky(direction, offset);
	}
	float foreground;
	vec4 disk = accretion_disk(path, offset, foreground);
	float rim = abs(path.impact - CRITICAL_IMPACT);
	float edge = bell(rim / (0.013 + pixel * 1.12));
	float halo = exp(-rim * 15.9) * 0.36 + 0.066 * exp(-rim * 2.91);
	vec3 photon = vec3(1.44, 0.67, 0.21) * (edge * 1.37 + halo);
	vec3 light = disk.rgb + disk.a * sky * visible + photon * (0.039 + 0.961 * foreground);
	return vec4(light, disk.a * visible);
}

vec4 horizon_volume(vec3 sight) {
	LightRay path = trace_light(sight);
	vec3 offset = vec3(seed_offset(), seed * 0.074);
	float pixel = horizon_path.y / render_size.y;
	vec4 field = disk_and_sky(path, sight, offset, pixel);
	// Higher-order images become much thinner than one pixel near
	// the critical curve. Integrate across its normal, keeping the
	// more distant disk and the foreground wind at one ray per pixel.
	float gap = abs(path.impact - CRITICAL_IMPACT);
	float edge = 1.0 - smoothstep(0.045, 0.087, gap);
	if (edge > 0.0) {
		float spread = pixel * 0.364;
		LightRay inside = ray_at_impact(path.radial, path.tangent, path.impact - spread);
		LightRay outside = ray_at_impact(path.radial, path.tangent, path.impact + spread);
		vec4 pair = disk_and_sky(inside, sight, offset, pixel) + disk_and_sky(outside, sight, offset, pixel);
		field = mix(field, 0.5 * pair, 0.62 * edge);
	}
	vec4 gas = disk_atmosphere(path, offset);
	vec4 wind = disk_wind(path, offset);
	vec3 light = wind.rgb + wind.a * (gas.rgb + gas.a * field.rgb);
	return vec4(light, field.a * gas.a * wind.a);
}
