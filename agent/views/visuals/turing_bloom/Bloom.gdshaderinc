// One projected 3D frame for petals, stamens and pollen. The positive z
// axis faces the viewer; all lengths except the last projection are local.
uniform vec4 blooms[6]; // center.xy and radius in pixels, local age
uniform vec4 traits[6]; // variation, roll, tilt, signed tool release
uniform vec4 breeze; // pointer.xy, falloff radius in pixels, strength
uniform sampler2D field_tex : filter_linear, repeat_disable;
uniform vec4 tissue_color : source_color;
uniform vec4 error_color : source_color;
uniform bool light_mode;
uniform float field_time;
uniform float pattern_mix;
uniform float drive;
uniform float pulse_age;
uniform float dissolve;

mat2 turn(float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

vec3 variation(float id) {
	vec3 p = fract(id * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

float wither(float release) {
	return max(smoothstep(0.16, 1.0, dissolve), smoothstep(0.32, 1.0, abs(release)));
}

float wave(float t) {
	float d = t - pulse_age * 1.2;
	return exp(-22.0 * d * d);
}

vec3 pose(vec3 point, vec4 trait) {
	float time = field_time * 0.59 + trait.x;
	float tilt = trait.z + 0.16 * sin(time) - 0.11 * pattern_mix;
	point.yz = turn(tilt) * point.yz;
	point.xy = turn(trait.y + 0.13 * cos(time * 0.77)) * point.xy;
	return point;
}

vec2 project_bloom(vec3 position, vec4 flower, vec4 trait) {
	float time = field_time * 0.49 + trait.x;
	vec2 drift = vec2(0.088 * cos(time), 0.074 * sin(1.54 * time));
	float stage = smoothstep(0.0, 1.24, flower.w) * (1.0 - wither(trait.w));
	float size = (0.34 + 0.66 * sqrt(stage)) * (1.0 + 0.024 * drive);
	return flower.xy + flower.z * (drift + size * position.xy / (1.0 - 0.19 * position.z));
}

// A common centerline keeps the drifting pollen and its silk support in
// register while the two ends of the garland sway independently.
vec2 garland(float t, float offset) {
	vec2 left = project_bloom(vec3(0.0), blooms[1], traits[1]);
	vec2 right = project_bloom(vec3(0.0), blooms[2], traits[2]);
	vec2 v = right - left;
	vec2 across = normalize(vec2(-v.y, v.x));
	float arch = sin(PI * t);
	float time = 0.61 * field_time;
	float bow = 0.44 + 0.31 * sin(t * 7.1 + 0.25 + 0.48 * cos(time));
	bow += 0.077 * sin(t * 12.5 - time + 1.6 * offset);
	bow += offset * (0.37 + 0.56 * cos(t * 11.3 - time * 0.73));
	return mix(left, right, t) + across * arch * blooms[2].z * bow;
}
