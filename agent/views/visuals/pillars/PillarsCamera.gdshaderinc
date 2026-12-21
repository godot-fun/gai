// In the central column, a second coordinate frame resolves substructure
// ten times smaller. Both passes share the same rays, including in portrait.
const vec3 CLUSTER = vec3(0.365, 0.348, 0.98);
const float FIELD_SCALE = 1.5;
uniform float sun_radius = 0.043;
uniform vec2 heading = vec2(1.0, 0.0);
uniform vec2 solar_axis;
uniform float loop_seconds;
uniform float phase;
uniform float core_time;
uniform float aspect;
uniform vec3 eye_local;
uniform vec3 eye_far;
uniform vec4 lens;

struct Flight {
	vec3 eye;
	vec2 aim;
	mat2 bank;
	float width;
	float focal;
};

Flight flight() {
	Flight view;
	// Narrow screens can compress the exterior panorama. Remove the squeeze
	// before entering the column so the sun and orbiting bodies stay spherical.
	float deep = smoothstep(-6.0, -1.9, eye_local.z) * (1.0 - smoothstep(0.6, 2.0, eye_local.z));
	float narrow = 1.0 - clamp(aspect, 0.25, 1.0);
	view.width = 1.0 - narrow * (1.0 - deep);
	view.focal = lens.w * (1.0 - 0.43 * narrow * deep);
	float roll = lens.z * view.width;
	view.bank = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll)));
	view.eye = eye_far;
	view.aim = lens.xy;
	view.aim.x += 0.05 * (1.0 - view.width);
	// Follow the transit a little longer on tall screens. Release the aim
	// smoothly before the close pass clears the stellar limb.
	float track = smoothstep(-0.63, -0.24, eye_local.z) * (1.0 - smoothstep(-0.117, -0.028, eye_local.z));
	vec2 target = -eye_local.xy / max(-eye_local.z, 0.091);
	view.aim += (target - view.aim) * track * min(narrow * 1.85, 0.93);
	// Once the camera faces down the plunge, follow the ignition front in
	// its own basis. Preserve a little lead room for the approaching turn.
	if (core_time > -11.0 && core_time < 0.0) {
		vec2 core = vec2(heading.x * eye_local.x - heading.y * eye_local.z, eye_local.y);
		float depth = -dot(heading.yx, eye_local.xz);
		float lock = smoothstep(-11.0, -7.1, core_time) * (1.0 - smoothstep(-2.2, -0.21, core_time));
		view.aim += (-core / max(0.00012, depth) - view.aim) * lock * min(0.87, narrow * 1.45);
	}
	return view;
}

vec3 flight_ray(Flight view, vec2 film) {
	vec2 direction = view.bank * film / view.focal;
	direction.x /= view.width;
	direction += view.aim;
	return vec3(heading.x * direction.x + heading.y, direction.y, heading.x - heading.y * direction.x);
}

// The interior is expressed in stellar radii. Its Z axis follows the
// plunge, so distant and very close gas can share fixed optical layers.
vec3 solar_axes(vec3 v) {
	return vec3(solar_axis.x * v.x - solar_axis.y * v.z, v.y, dot(solar_axis.yx, v.xz));
}

float immersion_at(vec3 eye) {
	float radius = length(eye);
	if (eye.z < 0.0) { return 1.0 - smoothstep(1.003, 1.647, radius); }
	return 1.0 - smoothstep(0.426, 1.164, radius);
}

vec2 project_direction(Flight view, vec2 direction) {
	vec2 screen = transpose(view.bank) * ((direction - view.aim) * vec2(view.width, 1.0)) * view.focal;
	return 0.5 + screen / (vec2(aspect, -1.0) * FIELD_SCALE);
}

vec2 project_cluster(Flight view) {
	vec2 direction = (CLUSTER.xy - view.eye.xy) / (CLUSTER.z - view.eye.z);
	return project_direction(view, direction);
}

float exterior_visibility() {
	return 1.0 - smoothstep(-2.4, -0.87, eye_local.z) + smoothstep(0.14, 1.05, eye_local.z);
}

// Rotate into the tool's own frame. The disk's major axis is perpendicular
// to the polar jets, even when the viewport aspect changes.
vec2 stellar_frame(vec2 delta, vec2 anchor) {
	float angle = 1.3 * sin(dot(anchor, vec2(8.7, 15.4)));
	vec2 axis = vec2(cos(angle), sin(angle));
	return vec2(dot(delta, axis), dot(delta, vec2(-axis.y, axis.x)));
}
