// The main camera and the falling grains use the same projection.
const float LENS = 0.89;
const vec2 TRAVELER_FOOT = vec2(1.82, 7.91);
const float TRAVELER_SIZE = 0.36;
const vec2 STAFF_TIP = vec2(0.31, 1.13);
const float STARFALL_HEIGHT = 0.625;

float vertical_scale(float aspect) {
	return 1.0 + 0.62 * (1.0 - smoothstep(0.37, 1.29, aspect));
}

vec3 eye_position(vec2 pointer_position, float time) {
	return vec3(-0.31 + pointer_position.x * 0.72 + 0.25 * sin(time * 0.21), 2.135 + pointer_position.y * 0.2,
	            0.59 + 0.5 * sin(time * 0.16));
}

vec2 framing_size(float aspect) {
	return vec2(clamp(aspect, 1.35, 2.24), vertical_scale(aspect));
}

float figure_scale(float aspect) {
	vec2 frame = framing_size(aspect);
	return aspect * frame.y / frame.x;
}
