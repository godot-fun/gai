// The canvas uses screen pixels. The sphere and the flights share a unit
// radius, a right-handed perspective camera and a single clock supplied by the effect.
uniform vec3 beam : source_color;
uniform vec3 cold : source_color;
uniform vec3 signal_color : source_color;
uniform bool light_theme;
uniform bool flyby;
uniform float radius_px;
uniform float elapsed;
uniform float energy;
uniform float analysis;
uniform float sweep;
uniform vec3 key_light;

float bell(float d) {
	return exp2(-d * d);
}

float hair(float pixels, float width) {
	return clamp(0.5 + width * 0.5 - abs(pixels), 0.0, 1.0) * min(1.0, width);
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Transparent light on dark glass. On paper retain the hue at low coverage
// and let the strongest highlights develop into deep, saturated ink.
vec4 expose(vec3 light) {
	float peak = max(light.r, max(light.g, light.b));
	if (light_theme) {
		float a = min(0.97, peak * 1.18);
		vec3 ink = light * (0.54 / max(0.001, peak));
		return vec4(ink * a, a);
	}
	return vec4(min(light, vec3(1.0)), min(peak, 1.0));
}
