shader_type canvas_item;
render_mode unshaded;

// Local x coordinates are measured from the left socket. The subdivided
// strip bends at the vertices; the fragment stage only shades its cross section.
uniform vec4 accent : source_color;
uniform vec4 spectral : source_color;
uniform vec4 glint : source_color;
uniform bool light_mode;
uniform float span;
uniform float hub_x;
uniform float hub_y;
uniform float bend_start;
uniform float column_start;
uniform float pitch;
uniform int columns;
uniform int occupied;
// Up to 14 tool branches and three register links per lane.
uniform int junction_count;
uniform float junctions[17];
uniform float packet_x;
uniform float seconds;
uniform float activity;
uniform float power;
uniform float extraction;
uniform float charge;
uniform float pinch;
uniform float release_phase;
// Return position and readout visibility. The pulse itself is drawn once
// above the merged lanes, so its exposure does not depend on lane count.
uniform vec2 reflected;
uniform float contraction;
// Time in pilot trips, mix into a short run's final sweep, returning light.
uniform vec3 pilot;
uniform vec2 wave;
uniform float strength;
uniform float amplitude;
uniform float freshness;
uniform float noise_amount;
uniform vec3 signal_mix;
uniform int echo_count;
uniform vec3 echoes[14];

varying vec2 local;
varying float signal_height;
varying float freedom;
varying float focus_width;
varying float rebound;

float glow(float d, float width) {
	float q = d / width;
	return 1.0 / (1.0 + q * q);
}

void vertex() {
	float x = VERTEX.x + 0.5 * span;
	local = vec2(x, VERTEX.y);
	// The two filaments share a tangent at every occupied connector.
	int i = clamp(int(floor((x - column_start) / pitch + 0.5)), 0, columns - 1);
	float distance_to_port = abs(x - column_start - float(i) * pitch);
	float clearance = (occupied & (1 << i)) != 0 ? smoothstep(12.0, 32.0, distance_to_port) : 1.0;
	for (int j = 0; j < junction_count; j++) {
		clearance = min(clearance, smoothstep(2.5, 17.0, abs(x - junctions[j])));
	}
	float intake = smoothstep(bend_start, hub_x, x);
	float output_side = smoothstep(hub_x, max(hub_x + 1.0, span), x);
	float envelope = smoothstep(0.0, 24.0, x) * (1.0 - smoothstep(bend_start - 6.0, bend_start + 20.0, x));
	freedom = clearance * envelope * smoothstep(0.0, 0.18, amplitude);
	// Let the optical jacket open between the last gate and the shell.
	float inlet = clamp((x - bend_start) / (hub_x - bend_start), 0.0, 1.0);
	focus_width = sin(PI * inlet) * smoothstep(20.0, 110.0, hub_x - bend_start) * smoothstep(0.0, 0.18, amplitude);
	float angle = TAU * x / span;
	float carrier = angle * clamp(span / 64.0, 3.0, 28.0);
	vec3 waves = vec3(9.2 * sin(carrier - seconds * 8.0) + 3.2 * sin(carrier * 1.68 - seconds * 13.0),
		6.8 * sin(angle * 5.0 - seconds * 6.0), 6.0 * sin(angle * 3.0 - seconds * 4.0));
	float offset = dot(signal_mix, waves) * freshness + (1.0 - dot(signal_mix, vec3(1.0))) * sin(angle * 2.0 - seconds * 2.2) * 3.5;
	for (int j = 0; j < echo_count; j++) {
		float d = abs(x - echoes[j].x) - echoes[j].y;
		offset += sin(d * 0.12) * exp(-abs(d) * 0.042) * echoes[j].z;
	}
	offset += noise_amount * 4.5 * sin(x * 0.43 + seconds * 18.0);
	signal_height = clamp(offset * amplitude, -13.0, 13.0) * freedom;
	float arc = intake - output_side;
	VERTEX.y += hub_y * arc;
	// The wave crosses the bent tracks at their projected radial distance.
	rebound = 0.0;
	if (wave.y > 0.0) {
		float gap = length(vec2(x - hub_x, hub_y * (1.0 - arc))) - wave.x;
		rebound = (glow(gap, 6.0) + 0.32 * glow(gap + 14.0, 12.0)) * wave.y;
		signal_height += freedom * wave.y * sin(gap * 0.13) * glow(gap + 8.0, 25.0) * 3.4;
	}
}

// Motes trail the front at different velocities. A stable seed per moving
// cell keeps them attached to the pulse, independent of the frame rate.
float spray(float x, float y, float behind, float speed, float side) {
	float cell = (x - speed * packet_x) * 0.054;
	vec2 seed = fract(sin(floor(cell) * vec2(35.61, 71.14) + side) * vec2(947.3, 524.7));
	float dx = (fract(cell) - 0.33 - seed.x * 0.34) * 18.52;
	float launch = smoothstep(0.0, 38.0, behind);
	float lift = (4.0 + seed.y * 15.0) * launch;
	float dy = y - side * lift - signal_height * (1.0 - launch);
	float size = 0.55 + seed.y * 0.4;
	float mote = glow(dy, size) * glow(dx, size * (1.2 + seed.x * 1.5));
	return mote * (0.47 + 0.53 * seed.x) * launch * (1.0 - smoothstep(40.0, 166.0, behind));
}

// Both branches leave the iris. The shorter readout reaches its socket
// first, while the left wave draws the conductors back to the inputs.
vec4 pilot_trace(float x, float y, float carrier, float d, float companion, float jacket, float ink, vec3 rgb, float alpha) {
	float trip = x < hub_x ? pilot.x : pilot.x * 1.57;
	float run = x < hub_x ? hub_x : max(1.0, span - hub_x);
	float head = run * smoothstep(0.0, 1.0, trip) - abs(hub_x - x);
	float scale = clamp(run * 0.024, 6.0, 29.0);
	float age = max(0.0, head) / scale;
	float done = smoothstep(1.0, 1.54, trip);
	float on = smoothstep(-1.21, 0.30, head / scale) * smoothstep(0.0, 0.13, trip);
	float live = smoothstep(0.0, 10.0, age);
	float base = max(alpha * mix(0.16, 1.0, live), 0.25 * glow(d, 0.86) + 0.32 * jacket) * on;
	// Clip only the extra light, never the conductor. The input takes
	// over the glow where the visible strip ends.
	float limit = 1.0 - smoothstep(17.0, 31.0, abs(y));
	limit *= smoothstep(0.0, min(22.0, 0.23 * run), min(x, span - x));
	float gain = limit * smoothstep(0.0, 0.13, trip) * (1.0 - smoothstep(0.95, 1.12, trip));
	gain *= smoothstep(-3.4, -0.82, head / scale);
	float trail = exp(-age * 0.29) * smoothstep(-0.92, 0.47, head / scale);
	float tip = glow(length(vec2(head * 0.57, carrier)), 2.07);
	float spike = glow(head, 0.86) * glow(carrier, 11.9);
	float blade = glow(head, scale) * (glow(d, 0.83) + 0.29 * glow(carrier, 5.3));
	float bow = glow(head - 0.043 * carrier * carrier, 1.08) * glow(carrier, 9.2);
	float silk = glow(d, 0.79) + 0.64 * glow(companion, 0.68) * freedom;
	float braid = smoothstep(0.0, 2.2, age) * freedom;
	float curl = 6.8 * sin(0.057 * head + 4.7 * trip) * braid;
	float thread = glow(carrier - curl, 0.65) + 0.67 * glow(carrier + curl * 0.72, 0.50);
	float light = (2.94 * tip + 0.58 * spike + 0.79 * blade + 0.45 * bow + 0.67 * silk * trail) * gain;
	float haze = (0.41 * glow(carrier, 7.5) + 0.17 * glow(carrier, 16.0)) * ink;
	float wake = (0.96 * thread * braid + haze) * trail * gain;
	float opacity = 1.0 - exp(-light - wake);
	vec3 white = light_mode ? mix(accent.rgb, glint.rgb, 0.74) : mix(glint.rgb, vec3(1.0), 0.94);
	vec3 color = mix(rgb, spectral.rgb, clamp(wake, 0.0, 1.0));
	return vec4(mix(color, white, 1.0 - exp(-1.6 * light)), mix(max(base, opacity), alpha, done));
}

void fragment() {
	float x = local.x;
	float y = local.y;
	float behind = packet_x - x;
	float wake = exp(-max(0.0, behind) / 108.0) * smoothstep(-12.0, 0.0, behind) * strength;
	float focus = glow(behind, 16.0) * strength;
	float readout = smoothstep(hub_x - 5.0, hub_x + 5.0, x);
	float spread = (2.8 + 2.2 * activity + wake * 2.4) * freedom;
	float twist = sin(0.087 * x - seconds * 5.0);
	float carrier = y - signal_height;
	float normal = clamp(length(vec2(dFdx(carrier), dFdy(carrier))), 1.0, 2.4);
	float d = carrier / normal;
	float companion = y + 0.54 * signal_height + spread * twist;
	companion /= clamp(length(vec2(dFdx(companion), dFdy(companion))), 1.0, 2.4);
	float hot = glow(d, 0.56 + activity * 0.12 + wake * 0.48);
	float cool = glow(companion, 0.52) * (0.31 + 0.26 * activity + 0.32 * wake) * freedom;
	float split = focus_width * (4.5 + 1.3 * sin(x * 0.07 - seconds * 4.0));
	float jacket = (glow(d - split, 0.56) + 0.73 * glow(d + split * 1.17, 0.53)) * focus_width;
	jacket *= 0.14 + 0.16 * activity + 0.46 * wake;
	float sheath = glow(carrier / min(normal, 1.38), 3.2) * (0.12 + 0.07 * activity + 0.31 * wake);
	float scatter = glow(carrier, 8.8) * (0.05 + 0.21 * wake);
	float core = glow(length(vec2(behind * 0.52, carrier)), 2.4) * strength;
	float flare = focus * (0.44 * glow(carrier, 7.6) + 0.66 * glow(behind, 0.94) * glow(carrier, 15.0));
	// Spectral line glides across the field behind the core of the pulse.
	float caustic = glow(companion + 2.4 * sin(x * 0.134 - 7.7 * seconds), 0.42) * wake * freedom;
	float sparks = 0.0;
	if (behind > 0.0 && behind < 166.0) {
		sparks = spray(x, y, behind, 0.72, -1.0) + spray(x, y, behind, 0.64, 1.0);
		sparks *= strength * (0.45 + 0.55 * activity);
	}
	// Accelerating reflections run inward along the last stretch of cable.
	float pickup = 0.0;
	if (charge > 0.0) {
		float ripples = 0.5 + 0.5 * cos((hub_x - x) * 0.08 + seconds * 21.0 + hub_y * 0.03);
		pickup = charge * glow(hub_x - x, 188.0) * (0.40 + pow(ripples, 4.0)) * (1.0 - readout);
	}
	// A reflected pulse returns to the input as the measurement travels out.
	float echo = 0.0;
	if (release_phase > 0.0 && release_phase < 1.0) {
		float distance_back = x - bend_start * (1.0 - release_phase);
		float tip = glow(distance_back, 10.0);
		float trail = exp(-max(0.0, distance_back) * 0.009) * smoothstep(-3.0, 12.0, distance_back);
		echo = (tip + 0.53 * trail) * smoothstep(0.0, 0.09, release_phase);
		echo *= (1.0 - smoothstep(0.68, 1.0, release_phase)) * (1.0 - readout);
	}
	float hue_shift = 0.36 + 0.3 * sin(x * 0.012 - seconds * 1.8);
	vec3 hue = mix(accent.rgb, spectral.rgb, hue_shift);
	vec3 rgb = mix(hue, spectral.rgb, smoothstep(0.0, 0.35, cool + caustic + jacket - hot));
	float shine = hot * (0.09 + 0.72 * wake) + core * 1.4 + flare * 0.46 + 0.28 * caustic + sparks;
	shine += (0.67 * pickup + rebound + 0.85 * echo) * glow(d, 2.9);
	rgb = mix(rgb, glint.rgb, clamp(shine, 0.0, 1.0));
	float ink = light_mode ? 0.46 : 1.0;
	float alpha = max(hot * (0.7 + 0.25 * wake), cool) + (sheath + scatter + flare) * ink + core;
	alpha += 0.52 * caustic + jacket + sparks;
	alpha += (0.46 * pickup + 0.92 * rebound) * (glow(d, 2.4) + 0.47 * glow(carrier, 9.0) * ink);
	alpha += echo * (glow(d, 1.27) + 0.85 * glow(d, 6.0) * ink);
	alpha *= 1.0 - pinch * 0.69;
	alpha *= 1.0 - smoothstep(23.0, 32.0, abs(y));
	alpha *= mix(1.0, 0.66, readout);
	if (pilot.x < 1.55 && pilot.y < 1.0) {
		vec4 trace = pilot_trace(x, y, carrier, d, companion, jacket, ink, rgb, alpha);
		rgb = mix(trace.rgb, rgb, pilot.y);
		alpha = mix(trace.a, alpha, pilot.y);
	}
	// Preserve the sharp white center as the first pulse crosses a gate.
	if (pilot.z > 0.0) {
		float aperture = glow(behind, 2.2) * glow(carrier, 1.36);
		float ray = glow(behind, 15.0) * glow(carrier, 0.61);
		float pulse = pilot.z * (0.96 * aperture + 0.24 * ray + 0.26 * glow(behind, 0.8) * glow(carrier, 7.1));
		vec3 white = light_mode ? mix(glint.rgb, accent.rgb, 0.21) : vec3(1.0);
		rgb = mix(rgb, white, min(1.0, pulse));
		alpha = max(alpha, pulse);
	}
	// Let the socket take over the bloom without cutting a straight edge
	// through the halo. Keep the conductor sharp all the way to the pin.
	float soften = light_mode ? 1.0 : (1.0 - pilot.y) * (1.0 - smoothstep(1.7, 2.95, pilot.x));
	if (soften > 0.0) {
		float end_fade = smoothstep(0.0, 19.0, min(x, span - x));
		alpha *= mix(1.0, end_fade, soften * smoothstep(1.2, 5.0, abs(y)));
	}
	// Fall off gently behind the final sweep as the source sockets extinguish.
	float drained = smoothstep(92.0, 360.0, behind) * 0.44;
	alpha *= 1.0 - extraction * mix(1.0, drained, smoothstep(0.0, 52.0, x));
	// Let the copper cool behind the returning crest, leaving a hairline.
	float cooling = smoothstep(0.0, clamp(x * 0.53, 8.0, 194.0), x - reflected.x);
	alpha *= 1.0 - 0.79 * reflected.y * cooling;
	// Erase the last hairline from the QPU back towards the closing ring.
	float delay = 0.56 * (1.0 - clamp(x / hub_x, 0.0, 1.0));
	alpha *= 1.0 - smoothstep(0.0, 0.44, contraction - delay);
	COLOR = vec4(rgb, clamp(alpha * power, 0.0, 1.0) * COLOR.a);
}
