shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

#include "res://agent/views/visuals/solar_system/shaders/tiger_stripes.gdshaderinc"

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec3 state; // seconds, exposure, offset for this visit
varying vec4 jet;
varying float spray;
varying vec2 transverse;

void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	float id = float(INSTANCE_ID);
	float lane = mod(id, 4.0) - 1.5;
	float row = mod(floor(id * 0.25), 4.0) - 1.5;
	float x = row * 0.206 + 0.068 * sin(lane * 7.68 + row * 24.0);
	float z = lane * FAULT_GAP + bend_fault(x);
	vec3 vent = vec3(x, -sqrt(1.0 - x * x - z * z), z);
	float bearing = TAU * (key.y + state.z);
	vec3 radial = vec3(cos(bearing), 0.0, sin(bearing));
	vec3 slant = vec3(0.076 * cos(35.7 * x), 0.0, 0.11 * sin(37.0 * z));
	vec3 normal = normalize(vent + slant);
	vec3 point;
	vec3 tangent;
	float width;
	float strength;
	float u = UV.y;
	spray = key.x;
	float surge = 0.71 + 0.29 * sin(1.8 * state.x + x * 9.0 + z * 36.1);
	float pressure = 0.73 + 0.40 * sin(17.1 * x + 2.94 * lane + state.z);
	if (spray > 0.5) {
		// Slower ice grains turn back under gravity. Give each streak the
		// local tangent of its own inclined parabola near the apex.
		float speed = (0.49 + key.z * 0.81) * pressure;
		float flight = 1.37 * speed;
		float age = fract(state.x / flight + key.w);
		float t = max(0.0, age - 0.011 * u) * flight;
		vec3 velocity = (normal + (0.18 + 0.39 * key.w) * radial) * speed;
		point = vent + t * (velocity - 0.73 * vent * t);
		tangent = velocity - 1.46 * vent * t;
		width = (0.00048 + 0.0024 * key.y * key.y);
		strength = smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(0.77, 1.0, age));
		strength *= 0.60 + 0.40 * cos(18.0 * state.x + bearing);
	} else {
		float height = (0.32 + 0.51 * key.y) * pressure * (0.73 + surge * 0.39);
		tangent = normalize(normal + (0.05 + 0.23 * key.w) * radial);
		point = vent * 0.988 + tangent * (height * u);
		width = 0.008 + height * u * (0.32 + 0.39 * key.z);
		strength = surge * mix(0.64, 0.98, key.y);
	}
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	vec3 crossway = cross(eye - point, tangent);
	VERTEX = point + crossway * ((UV.x * 2.0 - 1.0) * width / max(0.00001, length(crossway)));
	strength *= smoothstep(0.055, 0.23, length(eye - point));
	// Interpolate the physical distance to the axis. Direct UV interpolation
	// changes slope at every diagonal of the expanding trapezoids.
	transverse = vec2((UV.x * 2.0 - 1.0) * width, width);
	jet = vec4(key.y, key.z, key.w, strength * state.y);
}

void fragment() {
	float x = transverse.x / transverse.y;
	float h = UV.y;
	if (spray > 0.5) {
		float flash = exp(-x * x * 8.0) * sin(h * PI);
		ALBEDO = mix(vec3(0.35, 0.78, 1.0), vec3(1.0, 0.96, 0.89), jet.y);
		ALPHA = flash * jet.w;
	} else {
		float flow = h - state.x * (0.32 + jet.y * 0.23);
		vec2 st = vec2(x * (0.33 + 0.49 * h) + jet.z, flow * 0.27 + jet.x);
		float vapor = texture(field, st).r;
		float threads = texture(field, st * vec2(2.6, 1.75) + 0.21 * vapor).r;
		float grains = texture(field, st * vec2(6.1, 3.5) + 0.39 * threads).r;
		float axis = x + (vapor - 0.5) * 0.14 + (threads - 0.5) * 0.056;
		float shaft = exp(-abs(axis) * 7.3);
		float fog = exp(-axis * axis * 5.7);
		float mist = 0.41 * vapor + 0.52 * threads + 0.41 * grains;
		float density = (0.55 * shaft + 0.32 * fog * mist) * mist * (0.52 + 0.81 * grains);
		density *= (1.0 - smoothstep(0.06, 0.97, h)) / (0.72 + h * 2.5);
		ALBEDO = mix(vec3(0.26, 0.64, 1.0), vec3(0.87, 1.0, 1.0), clamp(shaft + h + jet.x * 0.33, 0.0, 1.0));
		ALPHA = min(0.82, density) * (1.0 - smoothstep(0.71, 1.0, abs(x))) * jet.w;
	}
}
