// Shared time, geometry and palette for the entire offscreen world.
// All colors are authored for the app's Compatibility render target.
uniform vec4 primary : source_color = vec4(0.078, 0.83, 1.0, 1.0);
uniform bool light_theme;
uniform float camera_distance = 4.4;
uniform float detail = 1.0;
uniform float deployment = 1.0;
// Elapsed time, integrated drive, energy, signed stream travel.
uniform vec4 motion;
// Direction and age of the last excitation.
uniform vec4 wave = vec4(0.0, 1.0, 0.0, 3.0);
// Reasoning, output, tool disk, alignment.
uniform vec4 form;
// Gaze in shell space, gaze weight and token activity.
uniform vec4 activity;
// Deep reasoning, waiting, signed outcome and seconds since the phase changed.
uniform vec4 behavior;
// Radius, aperture, signed return impulse and breathing phase.
uniform vec4 optics = vec4(0.345, 0.54, 0.0, 0.0);

const vec3 COBALT = vec3(0.067, 0.285, 1.0);
const vec3 ICE = vec3(0.696, 0.934, 1.0);
const vec3 GOLD = vec3(1.0, 0.546, 0.125);
const vec3 CHAMPAGNE = vec3(1.0, 0.865, 0.56);
const vec3 FAULT = vec3(1.0, 0.16, 0.063);
const vec3 NIGHT = vec3(0.014, 0.028, 0.058);
// Shared by the movable lens and the shutter that rides over its surface.
const float LENS_RADIUS = 0.61;
const float LENS_OFFSET = 0.126;

float sq(float x) { return x * x; }
float saturate(float x) { return clamp(x, 0.0, 1.0); }
float bell(float x) { return exp2(-x * x); }
float rest_lift(float distance_out) {
	float lift = 0.5 - 0.5 * cos(optics.w - 1.47 * distance_out);
	return sq(lift) * behavior.y * (1.0 - activity.z) * (1.0 - form.w);
}
vec2 polar(float a) { return vec2(cos(a), sin(a)); }
mat2 turn(float a) {
	vec2 t = polar(a);
	return mat2(t, vec2(-t.y, t.x));
}

vec3 safe_unit(vec3 v) {
	return v * inversesqrt(max(1e-12, dot(v, v)));
}

vec3 spin_about(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	return v * c + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - c);
}

// Preserve the integral of an engraved or luminous line below one pixel.
float stripe(float d, float width) {
	float w = max(width, 0.64 * fwidth(d));
	return bell(d / w) * width / w;
}

float attention(vec3 p) {
	vec2 cursor = p.xy / (1.0 - p.z / camera_distance) - activity.xy;
	return activity.z * exp2(-14.0 * dot(cursor, cursor)) * smoothstep(-0.28, 0.46, p.z);
}

float depth_light(vec3 p) {
	return smoothstep(-0.56, 0.54, p.z);
}

float charge(vec3 p) {
	float travel = dot(safe_unit(p), wave.xyz) - 1.18 + wave.w * 2.65;
	return bell(6.9 * travel) + 0.72 * attention(p);
}

// Keep highlight color as it approaches the display's white point.
vec3 finish_light(vec3 c) {
	vec3 above = max(c - 0.76, vec3(0.0));
	vec3 shoulder = min(c, vec3(0.76)) + 0.24 * above / (0.24 + above);
	return shoulder + (1.0 - shoulder) * (1.0 - exp2(-0.27 * max(0.0, max(c.r, max(c.g, c.b)) - 1.2)));
}

// Air perspective is a shift of surface pigment, with full depth coverage.
// The frontmost sockets and active tool paths always retain their contrast.
vec3 aerial(vec3 light, vec3 p, float priority) {
	float haze = (1.0 - smoothstep(-0.68, 0.16, p.z)) * (1.0 - priority);
	vec3 fog = light_theme ? vec3(0.61, 0.726, 0.86) : vec3(0.037, 0.121, 0.254);
	return mix(finish_light(light), fog, haze * (light_theme ? 0.36 : 0.25));
}
