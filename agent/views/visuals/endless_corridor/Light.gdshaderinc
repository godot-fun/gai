uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 accent : source_color;
uniform bool day;
uniform vec2 horizon;
uniform vec2 lamp;
uniform float span;
uniform float clock;
uniform float travel;
uniform vec3 activity; // reasoning, writing, tools
uniform float signal_phase;
uniform bool fault;

vec3 brass_light() {
	return day ? vec3(1.0, 0.72, 0.35) : vec3(1.0, 0.64, 0.27);
}

vec3 skylight() {
	return mix(vec3(0.29, 0.73, 1.0), accent.rgb, 0.40);
}

// A wave of light catches the inner mouldings one after another.
float pulse(float depth) {
	float u = (depth + 4.0 - 46.0 * signal_phase) / 3.6;
	return exp(-u*u);
}

vec3 beacon() {
	return fault ? vec3(1.0, 0.23, 0.10) : mix(accent.rgb, vec3(1.0), 0.32);
}

vec3 mist_color() {
	return day ? vec3(1.0, 0.91, 0.76) : vec3(0.50, 0.80, 0.86);
}
