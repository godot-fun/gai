// Each socket owns a fixed index so overlapping echoes never reassign dust.
// XY = screen bearing, Z = elapsed fraction, W = success +1, idle 0, error -1.
uniform vec3 success_color : source_color;
uniform vec3 failure_color : source_color;
uniform int wave_limit;
uniform vec4 wavefronts[8];

vec3 wave_origin(vec2 bearing) {
	float z = 1.0 / eye + 0.11;
	return vec3(bearing * vec2(1.0, -1.0) * sqrt(1.0 - z * z), z);
}

float wave_angle(float age) {
	return 0.16 + 2.07 * age * (1.47 - 0.47 * age);
}
