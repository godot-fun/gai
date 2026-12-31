shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float phase;
uniform float flare;
varying flat float part;
varying flat float jade;
varying vec3 local;
varying vec3 resting;

// A travelling bend along two opposite arcs in a circular pool. The
// radius changes more at the tail than at the skull. Neither fin can
// slide off the flank because they use the same station as the scales.
vec3 swim(float x, float t, float hand) {
	float current = 0.077 * sin(1.92 * t - 3.7 * x);
	float azimuth = t * 1.59 + hand * PI - 2.83 * x + current;
	float wave = sin(5.33 * t - x * 7.7 + hand);
	float depth = 0.407 + 0.103 * sin(4.96 * x - 0.2);
	depth += (0.017 + 0.119 * x * x) * wave + 0.064 * x;
	float lift = 0.043 * cos(t * 2.1 - 7.9 * x) + 0.024 * wave;
	return vec3(depth * cos(azimuth), depth * sin(azimuth), lift);
}

void vertex() {
	part = round(255.0 * COLOR.r);
	jade = float(INSTANCE_ID);
	float station = VERTEX.x;
	resting = VERTEX;
	vec3 center = swim(station, phase, jade);
	vec3 axis = normalize(swim(station + 0.001, phase, jade) - swim(station - 0.001, phase, jade));
	vec3 lateral = normalize(mix(vec3(-axis.y, axis.x, 0.0), vec3(normalize(center.xy), 0.0), 0.72));
	float undulation = 6.17 * phase - 7.69 * station;
	float wave = 0.071 * sin(undulation + jade) + 0.33 * COLOR.g * sin(undulation * 1.26);
	lateral = lateral * cos(wave) + cross(axis, lateral) * sin(wave);
	mat3 basis = mat3(axis, lateral, cross(axis, lateral));
	local = center + basis * vec3(0.0, 0.873 * VERTEX.y + COLOR.g * 0.019 * sin(undulation * 1.17), 0.83 * VERTEX.z);
	VERTEX = local;
	NORMAL = basis * NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	vec3 gilt = mix(vec3(1.0, 0.57, 0.136), vec3(0.064, 0.868, 0.724), jade);
	vec3 dark = mix(vec3(0.391, 0.036, 0.008), vec3(0.004, 0.091, 0.21), jade);
	vec3 pearl = mix(vec3(1.0, 0.94, 0.722), vec3(0.74, 1.0, 0.944), jade);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.1);
	float sun = clamp(dot(n, normalize(vec3(-0.57, 0.70, 0.58))) * 0.65 + 0.42, 0.0, 1.0);
	float glint = sparkle(r, vec3(-0.56, 0.54, 0.77), 34.0);
	float second = sparkle(r, vec3(0.72, -0.68, 0.39), 9.0);
	vec3 color = gilt;
	if (part == 0.0) {
		vec2 p = UV * vec2(17.0, 27.0);
		p.x += 0.5 * mod(floor(p.y), 2.0);
		vec2 cell = fract(p) - 0.5;
		float curl = fract(p.x + 0.84 * cell.y * cell.y);
		float lip = 1.0 - smoothstep(0.042, 0.116, abs(curl - 0.854));
		float relief = 0.46 + 0.47 * smoothstep(0.07, 0.84, curl) - 0.76 * cell.y * cell.y;
		float coat = smoothstep(0.23, 0.33, UV.x);
		float grain = stone_noise(vec2(resting.xy * 19.7) + vec2(9.1, 5.2) * jade);
		float freckle = stone_noise(resting.xy * 78.0);
		float patch = smoothstep(0.51, 0.673, grain + 0.09 * freckle);
		float spots = smoothstep(0.52, 0.70, stone_noise(9.3 * resting.xy + 0.21 * grain + jade) + 0.091 * freckle);
		patch *= smoothstep(0.24, 0.42, UV.x) * (1.0 - smoothstep(0.72, 0.93, UV.x));
		float plates = mix(0.95, relief, coat);
		vec3 enamel = mix(dark, gilt, 0.25 + 0.77 * sun);
		color = mix(enamel, dark, 0.47 * spots);
		color = mix(color, pearl, 0.78 * patch);
		color *= 0.44 + 0.63 * plates + (freckle - 0.5) * 0.086;
		color += pearl * coat * (lip * (0.43 + 0.24 * sun) + 0.13 * plates);
		float cheek = abs(UV.x + 0.18 * abs(resting.y) - 0.284);
		color *= 1.0 - 0.38 * exp(-cheek * 178.0);
		color += pearl * (0.28 * exp(-abs(cheek - 0.012) * 263.0) + rim * 0.41 + glint * 0.72 + 0.26 * second);
	} else if (part == 1.0) {
		float rib = 0.5 + 0.5 * cos(99.0 * UV.y + 1.47 * sin(5.0 * UV.x));
		float fringe = smoothstep(0.61, 0.97, UV.x);
		color = mix(dark, gilt, 0.16 + 0.44 * rib + 0.26 * sun);
		color = mix(color, pearl, 0.57 * fringe + 0.31 * pow(rib, 6.0));
		color += 0.23 * glint + rim * gilt * 0.32;
	} else if (part == 2.0) {
		color = dark * 0.25;
	} else if (part == 3.0) {
		color = vec3(1.0, 0.85, 0.376) * (0.64 + sun * 0.52);
	} else if (part == 4.0) {
		color = vec3(0.01, 0.007, 0.01) + glint * 0.43;
	} else if (part == 5.0) {
		color = vec3(1.0);
	} else if (part == 6.0) {
		color = pearl;
	} else {
		color = mix(dark, gilt, sun);
	}
	float net = sin(14.0 * local.x + 3.17 * sin(7.1 * local.y + phase)) + sin(9.0 * local.y - 1.74 * phase);
	color += pearl * exp(-abs(net) * 17.0) * 0.176;
	color += gilt * (flare + 0.08) * 0.104;
	ALBEDO = color;
}
