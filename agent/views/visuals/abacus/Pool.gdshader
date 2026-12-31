shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

#include "res://agent/views/visuals/abacus/Water.gdshaderinc"

uniform float phase;
uniform float flare;
uniform bool daylight;

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(max(0.0, width - aa * 0.46), width + aa * 0.64, abs(d));
}

float steps(float a, float divisions, float r) {
	return abs(fract(a * divisions / TAU + 0.5) - 0.5) * r * TAU / divisions;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0);
	float radius = length(p);
	float pixel = max(fwidth(p.x), fwidth(p.y));
	if (radius > 1.0) { discard; }
	float a = atan(p.y, p.x + 0.0001);
	float t = phase * 1.59;
	float orbit = a - t;
	float sun = 0.5 + 0.5 * sin(3.0 * a - 0.37 * phase);
	vec3 gold = mix(vec3(0.54, 0.248, 0.064), vec3(1.0, 0.84, 0.47), 0.49 + 0.51 * sun);
	vec3 silver = vec3(0.74, 1.0, 0.91);
	vec3 warm = vec3(0.99, 0.49, 0.087);
	vec3 cold = vec3(0.023, 0.728, 0.70);
	vec3 deep = daylight ? vec3(0.064, 0.152, 0.17) : vec3(0.003, 0.028, 0.071);

	// Two eddies under the koi. Reflected glints run along the
	// caustics, rolling over a darker, slower layer of lacquer.
	float bend = 2.62 * radius + 0.28 * sin(radius * 5.81 + 0.39 * phase);
	float swirl = orbit + bend;
	float flow = 0.5 + 0.5 * cos(swirl - 0.51);
	vec3 tint = mix(cold, warm, smoothstep(0.12, 0.88, flow));
	vec2 q = vec2(cos(swirl), sin(swirl)) * radius;
	float warp = stone_noise(q * 3.4 + phase * 0.48);
	float vein = stone_noise(q * 5.27 + 3.16 * warp - 0.16 * phase);
	float ripple = abs(sin(12.0 * q.x + 3.1 * warp + phase) + 0.47 * cos(17.0 * q.y - phase));
	float water = exp(-9.6 * ripple) * (0.041 + 0.18 * vein);
	float wake = abs(radius - (0.57 + 0.141 * cos(2.0 * swirl + 0.6 * phase)));
	water += (0.085 + 0.155 * smoothstep(0.43, 0.85, vein)) * exp(-2.6 * wake);
	float thread = abs(sin(swirl * 2.0 + warp * 2.6 + 0.62));
	water += (0.07 + 0.12 * sun) * exp(-thread * 15.0) * smoothstep(0.03, 0.6, radius);
	vec3 color = deep + tint * water + vec3(0.025, 0.076, 0.115) * warp;
	color *= 1.0 - 0.37 * smoothstep(0.63, 0.88, radius);
	for (int i = 0; i < 2; i++) {
		float hand = float(i);
		float heading = t + hand * PI + 0.077 * sin(1.92 * phase);
		float r = 0.3865 + 0.017 * sin(5.33 * phase + hand);
		vec2 head = r * vec2(cos(heading), sin(heading));
		vec2 offset = p - head;
		float distance_to_nose = length(offset);
		float ahead = dot(offset, vec2(-sin(heading), cos(heading)));
		float lick = distance_to_nose - 0.017 * sin(a * 5.0 + t);
		float bow = abs(fract(lick * 9.0 - t * 1.18) - 0.5);
		float ring = line(bow, 0.036, pixel * 9.0) * smoothstep(-0.08, 0.14, ahead);
		color += (i == 0 ? warm : cold) * ring * exp(-5.33 * lick) * 0.86;
		float station = clamp(mod(heading - a, TAU) / 2.83, 0.0, 1.0);
		float depth = 0.407 + 0.103 * sin(4.96 * station - 0.2) + 0.064 * station;
		float shade = exp(-35.0 * pow(abs(radius - depth), 2.0)) * sin(station * PI);
		color *= 1.0 - 0.77 * shade;
		color += silver * 0.26 * exp(-5.6 * distance_to_nose);
	}
	float sunbeam = caustics(p, phase);
	color += mix(tint, silver, 0.23) * (0.23 + 0.18 * vein) * sunbeam;
	// Tiny reflective air pockets shear around the two currents.
	for (int layer = 0; layer < 2; layer++) {
		vec2 bubbles = vec2(a * 8.0 / PI, radius * 6.9 + 0.46 * sin(2.0 * orbit));
		bubbles.x += float(layer) * 8.766 - phase * (2.14 + 1.15 * float(layer));
		vec2 cell = floor(bubbles);
		float seed = hash21(vec2(mod(cell.x, 16.0), cell.y));
		vec2 offset = (fract(bubbles) - 0.5) * vec2(PI * radius / 8.0, 0.145);
		float size = 0.004 + 0.019 * seed * seed;
		float rim = line(length(offset) - size, 0.002, pixel);
		vec2 lamp = vec2(-0.46, 0.49) * size;
		float highlight = exp(-3.1 * length(offset - lamp) / max(pixel, size));
		float density = smoothstep(0.21, 0.49, radius) * smoothstep(0.58, 0.87, seed);
		color += silver * density * (0.48 * rim + 1.27 * highlight);
	}
	float dust = stone_noise(q * 149.0);
	color += gold * 0.64 * smoothstep(0.886, 0.976, dust);
	float core = exp(-radius * 14.0) * (1.0 + 0.26 * cos(phase * 3.0));
	color += silver * (core + 0.38 * line(radius - 0.09, 0.0026, pixel));
	if (radius > 0.819) {
		float edge = radius - 0.901;
		float ring = line(edge - 0.063, 0.0061, pixel);
		ring += 0.82 * line(edge - 0.075, 0.0021, pixel);
		ring += 0.61 * line(edge + 0.041, 0.0033, pixel) + line(edge + 0.052, 0.0041, pixel);
		ring += 0.47 * line(edge + 0.074, 0.0022, pixel);
		float marks = line(steps(a + t * 0.16, 144.0, radius), 0.003, pixel);
		float meridian = line(steps(a + t * 0.16, 24.0, radius), 0.005, pixel);
		ring += marks * line(edge - 0.036, 0.012, pixel) * 0.68;
		ring += meridian * line(edge - 0.019, 0.031, pixel);
		float dot_arc = length(vec2(steps(a + t * 0.16, 24.0, radius), edge + 0.021));
		ring += line(dot_arc, 0.009, pixel);
		float sun_arc = steps(a + t * 0.16, 12.0, radius);
		ring += line(abs(edge + 0.021) + sun_arc - 0.024, 0.0034, pixel);
		color = mix(color, deep * 0.48, smoothstep(0.836, 0.867, radius));
		vec3 fillet = gold + (0.28 + 0.37 * flare) * pow(sun, 6.0);
		color = mix(color, fillet, min(1.0, ring));
		color += tint * exp(-abs(radius - 0.844) * 78.0) * 0.57;
		color += (gold * (0.4 + sun)) * smoothstep(0.982, 1.0, radius);
	}
	ALBEDO = color;
}
