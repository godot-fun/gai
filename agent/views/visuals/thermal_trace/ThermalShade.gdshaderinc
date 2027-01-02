// The previous viewport already contains the thermal image. The sensor and
// display share these endpoints so even a moving white-hot plume subtracts
// out of the next measurement. No screen readback to the CPU is needed.
uniform bool daylight = false;
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

float paper_level() {
	return daylight ? 1.0 : 0.048;
}

float ink_level() {
	return daylight ? 0.06 : 0.958;
}

float coverage(float luma) {
	float w = clamp((luma - paper_level()) / (ink_level() - paper_level()), 0.0, 1.0);
	return w + 0.25 * smoothstep(0.16, 0.58, w) * (1.0 - w);
}

vec3 ink_color(float heat) {
	float warmth = smoothstep(0.19, 0.49, heat);
	return daylight
		? mix(vec3(0.043, 0.066, 0.16), vec3(0.12, 0.012, 0.087), warmth)
		: mix(vec3(0.88, 0.944, 1.0), mix(vec3(1.0, 0.84, 0.60), vec3(1.0, 0.995, 0.903), smoothstep(0.38, 0.71, heat)), warmth);
}

// Trace only the warmer contours, leaving fine text and cold surfaces quiet.
vec3 isotherms(vec4 plate) {
	float band = abs(fract(plate.a * 8.0) - 0.5);
	float ridge = (1.0 - smoothstep(0.0, 0.14, band)) * smoothstep(0.30, 0.59, plate.a);
	return mix(plate.rgb, vec3(1.0, 0.88, 0.69), 0.185 * ridge);
}
