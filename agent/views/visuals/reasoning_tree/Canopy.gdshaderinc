// Design units are relative to the foot of the tree. Identical displacement on
// coincident points keeps stems, tassels and the tips of branches joined.
uniform float seconds;
uniform float year_phase; // 0 spring, 1 summer, 2 autumn, 3 winter
uniform float landing;
uniform float growth;
uniform float launch;
uniform float aspect_scale = 1.0;
uniform vec2 gaze; // damped pointer relative to the center, in [-1, 1]
uniform vec4 wind; // pointer in design units, filtered velocity
uniform vec4 activity; // reasoning, content, season, wave clock
uniform float finish = -1.0;
uniform bool night = true;
uniform vec3 accent : source_color;
uniform vec4 calls[12]; // state, age, time since result, pond impact x

uniform float drop_time;
uniform float leap_time;
uniform vec4 leap; // launch time, takeoff x, landing x, palette sign
const float FLIGHT_TIME = 0.84;
const vec2 MOON_CENTER = vec2(488.0, -635.0);
const float INNER_RING = 98.0;
const float OUTER_RING = 112.0;

// Lift the moon clear of the right wing, then bring it back to meet the flight.
float moon_rise() {
	return smoothstep(0.46, 1.52, finish) * (1.0 - smoothstep(2.07, 3.23, finish));
}

vec2 moon_center() {
	vec2 shift = gaze * vec2(17.0, 8.0) * (1.0 - smoothstep(0.0, 0.93, finish));
	return MOON_CENTER + shift + vec2(174.0, -73.0) * moon_rise();
}

float moon_scale() {
	return 1.0 + 0.46 * moon_rise();
}

// A moving front crosses the crown, with a slight delay between neighboring
// twigs. Adjacent weights sum to one, including the transition through New Year.
vec4 seasons(float offset) {
	vec4 days = vec4(year_phase + offset + 2.0) - vec4(0.0, 1.0, 2.0, 3.0);
	return 1.0 - smoothstep(vec4(0.24), vec4(0.76), abs(mod(days, 4.0) - 2.0));
}

float season_delay(vec2 p) {
	return 0.00028 * p.x - 0.00014 * (p.y + 398.0) + 0.039 * sin(0.012 * p.x - p.y * 0.017);
}

vec3 jade(float t) {
	vec3 deep = night ? vec3(0.023, 0.108, 0.262) : vec3(0.026, 0.14, 0.23);
	vec3 mid = night ? vec3(0.02, 0.70, 0.66) : vec3(0.025, 0.39, 0.39);
	vec3 light = night ? vec3(0.62, 0.98, 0.92) : vec3(0.12, 0.64, 0.54);
	mid = mix(mid, accent, 0.18);
	return mix(mix(deep, mid, smoothstep(0.0, 0.63, t)), light, smoothstep(0.58, 1.0, t));
}

vec3 gold(float t) {
	vec3 umber = night ? vec3(0.35, 0.145, 0.065) : vec3(0.35, 0.11, 0.035);
	vec3 amber = night ? vec3(0.986, 0.652, 0.255) : vec3(0.66, 0.27, 0.055);
	vec3 pearl = night ? vec3(1.0, 0.986, 0.81) : vec3(0.96, 0.60, 0.16);
	return mix(mix(umber, amber, smoothstep(0.0, 0.65, t)), pearl, smoothstep(0.58, 1.0, t));
}

vec3 ember() {
	return night ? vec3(1.0, 0.31, 0.22) : vec3(0.77, 0.075, 0.042);
}

float influence(vec2 p) {
	vec2 delta = (p - wind.xy) / 118.0;
	return exp2(-dot(delta, delta));
}

vec2 breeze(vec2 p) {
	float weight = smoothstep(0.0, 670.0, -p.y);
	float wave = sin(seconds * 0.73 - p.x * 0.006 + p.y * 0.002) + 0.29 * sin(p.y * 0.026 + seconds * 1.13 + p.x * 0.008);
	vec2 sway = vec2(10.0 * wave, 3.6 * sin(0.93 * seconds - p.x * 0.011));
	return (sway + 27.0 * wind.zw * influence(p)) * weight;
}

float swing(float limb) {
	return 7.0 * sin(limb * 1.8 + seconds * 1.59) + 4.0 * cos(limb * 0.47 + seconds * 0.62);
}

float bell(float x) {
	return exp2(-x * x);
}

float route(float distance, vec4 call) {
	float t = call.x > 0.5 ? call.y : launch;
	return bell((t - distance * 0.32) * 20.0);
}

float signal_at(float distance, vec4 call) {
	float front = fract((activity.w - distance * 0.9) * 0.5 + 0.5) - 0.5;
	float pulse = bell(front * 16.0) * (0.32 + activity.x * 0.63);
	if (call.x > 0.5) {
		pulse += 1.35 * route(distance, call);
		pulse += call.x < 1.5 ? 0.38 : 0.0;
	} else if (call.x < -0.5) {
		pulse += 1.42 * route(distance, call);
	}
	pulse += bell((growth - distance) * 12.0);
	if (finish >= 0.0) {
		pulse += 1.23 * bell((finish - distance * 0.56) * 4.0);
	}
	return pulse;
}
