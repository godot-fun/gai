// Coordinates use the shorter viewport dimension. Both clocks are driven by the controller
// so an off-screen simulation, a paused preview and a live run follow the same paths.
uniform vec2 extent = vec2(1.77778, 1.0);
uniform vec2 origin;
// A returning figure can drift through another scene at a different scale.
uniform vec3 framing = vec3(0.0, 0.0, 1.0);
uniform int staging;
uniform float scene_strength;
uniform vec4 accent_color : source_color = vec4(0.0, 0.84, 0.68, 1.0);
uniform vec4 success_color : source_color = vec4(0.3, 0.78, 0.45, 1.0);
uniform vec4 error_color : source_color = vec4(0.85, 0.3, 0.3, 1.0);
uniform float age;
uniform float flow_time;
uniform float energy;
uniform float detail;
uniform float output_pulse;
uniform float tool_pulse;
uniform float tool_angle;
uniform float tool_presence;
uniform float success_pulse;
uniform float failure_progress;
uniform float failure_pulse;
uniform float completion;
uniform float whale_presence;

// Form number, local time, variation, number of parametric surfaces.
uniform vec4 act;
uniform vec4 next_act;
uniform float transition;
uniform int gesture;
uniform bool alternate;
uniform int path_id;

float path_order() {
	return 3.0 + floor(float(path_id) / 8.0);
}

const int WHIRL = 0;
const int RUSH = 1;
const int HELIX = 2;
const int LEMNISCATE = 3;
const int SNOWFLAKE = 4;
const int ORRERY = 5;
const int WAVE = 6;
const int FOLD = 7;
const int CASCADE = 8;
const int FLIGHT = 9;

const int AURORA = 0;
const int BUTTERFLY = 1;
const int LOTUS = 2;
const int KOI = 3;
const int MEDUSA = 4;
const int TREE = 5;
const int PLANET = 6;
const int PHOENIX = 7;
const int DRAGON = 8;
const int HORIZON = 9;
const int PEACOCK = 10;
const int STAG = 11;
const int MANTA = 12;
const int LILIUM = 13;
const int NAUTILUS = 14;
const int CLOCK = 15;
const int ROSETTE = 16;
const int RIFT = 17;
const int BINARY = 18;
const int PAGODA = 19;
const int CITY = 20;
const int BEACON = 21;
const int ISLES = 22;
const int ARCADES = 23;
const int DUNES = 24;
const int TUNDRA = 25;
const int GROVE = 26;
const int REEF = 27;
const int AIRSHIP = 28;
const int GALLEON = 29;
const int TRAIN = 30;
const int FRACTAL = 31;
const int MURMURATION = 32;

const int MOON = 0;
const int GIANT = 1;
const int ECLIPSE = 2;
const int SISTERS = 3;
const int STREAM = 4;
const int NEBULA = 5;
const int DAWN = 6;
const int RAINBOW = 7;

const int FIREWORKS = 0;
const int METEORS = 1;
const int PETALS = 2;
const int STORM = 3;
const int SNOW = 4;
const int FIREFLIES = 5;
const int FLOCK = 6;
const int FOUNTAIN = 7;
const float SHORE = 0.118;

float orbit_scale() {
	return clamp(0.64 * max(extent.x, extent.y), 0.74, 1.0);
}

// The opening has no burst. On subsequent visits to the aurora, the core
// launches two jets after the dust settles. The shell expands and cools.
float nova_time() {
	return int(act.x) == AURORA && age > 35.0 ? clamp((act.y - 4.13) / 2.49, 0.0, 1.0) : 0.0;
}

float nova_radius(float u) {
	return 0.119 + 0.74 * (1.0 - (1.0 - u) * (1.0 - u));
}

float form_radius(int form) {
	if (form == HORIZON) { return 0.109 - 0.028 * whale_presence; }
	if (form == DRAGON) { return 0.054; }
	if (form == PHOENIX) { return 0.036; }
	if (form == PLANET) { return 0.197 * orbit_scale(); }
	if (form == TREE) { return 0.062; }
	if (form == MEDUSA) { return 0.046; }
	if (form == KOI) { return 0.065; }
	if (form == BUTTERFLY) { return 0.042; }
	if (form == LOTUS) { return 0.066; }
	return 0.121;
}

float passage() {
	return smoothstep(0.0, 1.0, transition);
}

const vec3 WARM = vec3(1.0, 0.38, 0.075);
const vec3 COLD = vec3(0.052, 0.79, 1.0);

mat2 turn(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

vec2 axis(float a) {
	return vec2(cos(a), sin(a));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x);
	float b = mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x);
	return mix(a, b, f.y);
}

float turbulence(vec2 p) {
	float value = 0.0;
	float weight = 0.52;
	for (int i = 0; i < 4; i++) {
		value += weight * noise(p);
		p = mat2(vec2(1.61, 1.15), vec2(-1.15, 1.61)) * p + 23.0;
		weight *= 0.49;
	}
	return value;
}

float closing() {
	return smoothstep(0.02, 0.59, completion);
}

float heart_radius() {
	float birth = smoothstep(0.0, 0.59, age);
	float pulse = 0.0025 * sin(age * 1.75) + 0.004 * sin(PI * output_pulse);
	float radius = mix(form_radius(int(act.x)), form_radius(int(next_act.x)), passage());
	float between = 1.0 - smoothstep(0.04, 0.347, abs(transition - 0.5));
	radius = mix(radius, (gesture == RUSH || (alternate && gesture == HELIX)) ? 0.029 : 0.058, between);
	radius *= framing.z;
	radius = mix(radius, max(radius, 0.121), tool_presence);
	return max(0.001, birth * (radius - 0.011 * (1.0 - energy) + pulse) * (1.0 - closing()));
}

float portrait_amount() {
	return 1.0 - smoothstep(0.76, 1.2, extent.x / extent.y);
}

float ring_tilt(vec4 cue) {
	float roll = staging == 0 ? 0.0 : 0.36 + 0.523 * sin(3.71 * float(staging) + cue.z * 6.1);
	return -0.32 + roll * scene_strength + 0.184 * sin(0.48 * cue.y + 5.6 * cue.z) - portrait_amount() * 0.97;
}

float ring_elevation(vec4 cue) {
	float sweep = sin(0.77 * cue.y + cue.z * 4.83);
	float close = 0.341 * smoothstep(2.1, 6.1, cue.y) * float(staging % 2);
	return 0.298 + 0.176 * sweep + close * scene_strength;
}

vec3 ring_sun(vec4 cue) {
	float a = 3.64 + 0.61 * smoothstep(1.7, 8.1, cue.y);
	return normalize(vec3(axis(a), -1.11 + 1.45 * smoothstep(2.17, 7.52, cue.y)));
}

// The glass and the released stars share a logarithmic spiral in the same inclined plane.
float galaxy_tilt(float t) {
	return 0.48 + 0.18 * sin(t * 0.31) + portrait_amount() * 0.84;
}

float galaxy_aspect(float t) {
	return 2.23 - 0.47 * cos(t * 0.27);
}

float spiral_angle(float orbit, float t) {
	return 2.93 * log(orbit + 0.21) - t * 0.33;
}

float release_scale() {
	float remaining = clamp(2.0 - 2.0 * completion, 0.0, 1.0);
	return 0.014 + 0.78 * (1.0 - remaining * remaining);
}

// An ejection starts tangent to the glass. Use the ray/rectangle intersection for its
// destination and bend only the first part, so even a horizontal shot on ultrawide stays in view.
vec2 comet(float progress) {
	vec2 ray = axis(tool_angle);
	vec2 bounds = (0.465 * extent - sign(ray) * origin) / max(abs(ray), vec2(0.001));
	float reach = min(bounds.x, bounds.y);
	float bend = max(0.0, 1.0 - progress / 0.65);
	float r = heart_radius() + 0.27 * progress;
	r += (reach - heart_radius() - 0.27) * progress * progress;
	return r * axis(tool_angle + 2.12 * bend * bend);
}

vec3 comet_color() {
	return success_pulse > 0.0 ? success_color.rgb : mix(COLD, accent_color.rgb, 0.58);
}
