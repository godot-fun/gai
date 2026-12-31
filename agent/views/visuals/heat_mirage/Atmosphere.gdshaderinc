// The integral of each motion is continuous even across new input bursts.
uniform vec3 clock; // time, signed wind distance, extent of the mirage
uniform float rise; // integrated vertical convection
uniform vec2 duct; // phase and strength of the temperature inversion
uniform vec3 activity; // thermal lift, crosswind, solar glow
uniform sampler2D turbulence : repeat_enable, filter_linear;
uniform vec4 accent : source_color;
uniform bool light_theme;
uniform vec4 sky_bounds; // left, top, width, height in world units
uniform float suspension;

vec4 cells(vec2 p) {
	vec2 f = fract(p);
	return textureLod(turbulence, (floor(p) + f*f*(3.0 - 2.0*f) + 0.5) / 128.0, 0.0);
}

float fog(vec2 p) {
	vec4 layers = vec4(cells(p).r, cells(p*2.07).g, cells(p*4.31).b, cells(p*8.55).a);
	return dot(layers, vec4(0.51, 0.27, 0.145, 0.075));
}

float bell(float x) {
	return exp(-x*x);
}

// The same ephemeris drives both discs, the illumination of the clouds,
// the highlight on the salt and the direction of the caravan's shadows.
uniform vec3 camera; // travel along the image plane, focal scale
uniform vec4 orbit; // sun.xy, moon.zw
uniform float night;
const float RADIUS = 0.146;
const float MOON_RADIUS = 0.092;

vec2 key_light() {
	return mix(orbit.xy,orbit.zw,smoothstep(0.18,0.83,night));
}

vec3 airglow() {
	vec3 amber = mix(vec3(1.0,0.646,0.239),vec3(1.0,0.228,0.113),4.0*night*(1.0-night));
	return mix(amber,vec3(0.222,0.766,1.0),night);
}

// Air drifts towards the left. The inversion reaches different towers,
// and different heights on the same tower, at slightly different times.
float heat_front(vec2 p) {
	float phase = duct.x + p.x*1.68 - p.y*1.45;
	float wave = 0.5 + 0.5*cos(phase);
	return wave*wave*wave*wave*duct.y;
}

vec2 sky_uv(vec2 p) {
	return (p - sky_bounds.xy) * vec2(1.0, -1.0) / sky_bounds.zw;
}
