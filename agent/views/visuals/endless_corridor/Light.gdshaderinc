uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 accent : source_color;
uniform bool day;
uniform vec2 horizon;
uniform vec2 lamp;
uniform float span;
uniform float clock;
uniform float travel;
uniform float opening;
uniform vec2 takeoff; // normalized flight time and height above water
uniform vec3 activity; // reasoning, writing, tools
uniform float signal_phase;
uniform bool fault;

// Expand both halves of the letter atlas to accommodate the opening wings.
float paper_radius() {
	return 1.02 + 1.26 * smoothstep(0.015, 0.23, takeoff.x);
}

vec3 brass_light() {
	return day ? vec3(1.0, 0.72, 0.35) : vec3(1.0, 0.64, 0.27);
}

vec3 skylight() {
	return mix(vec3(0.29, 0.73, 1.0), accent.rgb, 0.40);
}

// A successful call sends light down the gallery. A failure brings
// a warm pulse back along the same arches, clear of the text.
float pulse(float depth) {
	float crest = fault ? mix(24.0, -6.0, signal_phase) : mix(-3.0, 36.0, signal_phase);
	float u = (depth - crest) / 3.25;
	float strength = smoothstep(0.0, 0.09, signal_phase) * (1.0 - smoothstep(0.86, 1.0, signal_phase));
	return strength * exp(-u*u);
}

vec3 beacon() {
	vec3 normal = mix(accent.rgb, vec3(1.0), 0.32);
	return fault ? mix(vec3(1.0, 0.23, 0.10), normal, smoothstep(0.76, 1.0, signal_phase)) : normal;
}

vec3 mist_color() {
	return day ? vec3(1.0, 0.91, 0.76) : vec3(0.50, 0.80, 0.86);
}

// Network of refracted light made by two crossing trains of waves.
float caustic(vec2 plane, float seconds) {
	vec2 wind = vec2(seconds * 0.012, -seconds * 0.007);
	vec2 warp = vec2(texture(grain, plane * 0.57 + wind).r, texture(grain, plane.yx * 0.81 - wind).r);
	vec2 p = plane + 0.079 * (warp - 0.5);
	float a = texture(grain, p + wind).r;
	float b = texture(grain, p * 1.23 - wind * 1.6).r;
	float edge = abs(a + 0.36 * b - 0.66);
	return (exp(-edge * 40.0) + 0.40 * exp(-edge * 10.4)) * smoothstep(0.26, 0.79, b);
}
