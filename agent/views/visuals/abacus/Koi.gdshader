shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

#include "res://agent/views/visuals/abacus/Water.gdshaderinc"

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
	lateral = normalize(lateral - axis * dot(lateral, axis) * 0.74);
	float undulation = 6.17 * phase - 7.69 * station;
	float wave = 0.071 * sin(undulation + jade) + 0.33 * COLOR.g * sin(undulation * 1.26);
	lateral = lateral * cos(wave) + cross(axis, lateral) * sin(wave);
	mat3 basis = mat3(axis, lateral, cross(axis, lateral));
	local = center + basis * vec3(0.0, 0.873 * VERTEX.y + COLOR.g * 0.019 * sin(undulation * 1.17), 0.83 * VERTEX.z);
	// The long pectorals curl inwards as they brush the rim.
	float radius = length(local.xy);
	if (radius > 0.694) {
		float reach = radius - 0.694;
		local.xy *= (0.694 + reach / (1.0 + 12.0 * reach)) / radius;
		local.z -= 0.57 * reach;
	}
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
		vec2 p = UV * vec2(19.0, 30.0);
		p.x += 0.5 * mod(floor(p.y), 2.0);
		vec2 cell = fract(p) - 0.5;
		float curl = fract(p.x + 0.83 * cell.y * cell.y);
		float lip = 1.0 - smoothstep(0.031, 0.119, abs(curl - 0.856));
		float relief = 0.32 + 0.57 * smoothstep(0.07, 0.84, curl) - 0.55 * cell.y * cell.y;
		float coat = smoothstep(0.244, 0.315, UV.x);
		vec2 skin = resting.xy + jade * vec2(3.655, 9.455);
		float grain = stone_noise(27.5 * skin);
		float freckle = stone_noise(131.0 * skin);
		float fleck = stone_noise(64.0 * skin + 0.11 * grain);
		float cloud = stone_noise(9.9 * skin + 0.19 * grain);
		float sumi = smoothstep(0.57, 0.708, cloud + 0.13 * fleck);
		float patch = smoothstep(0.64, 0.734, stone_noise(12.9 * skin) + grain * 0.14 + 0.086 * freckle);
		vec2 cap = (resting.xy - vec2(0.106, 0.003)) / vec2(0.063, 0.094);
		float crown = 1.0 - smoothstep(0.86, 1.03, length(cap) + 0.26 * grain - 0.17 * fleck);
		float spots = mix(1.0 - crown, patch, coat);
		float plates = mix(0.91, relief, coat);
		vec3 enamel = mix(dark, gilt, 0.12 + 0.74 * sun);
		vec3 pigment = mix(vec3(0.93, 0.114, 0.034), vec3(0.004, 0.252, 0.308), jade);
		color = mix(enamel, pigment, 0.66 * sumi * coat + 0.53 * crown);
		color = mix(color, pearl, (0.63 + 0.34 * grain) * spots);
		color *= (0.35 + 0.83 * plates + (freckle - 0.5) * 0.115) * (0.72 + 0.31 * sun);
		float edge = smoothstep(0.75, 0.92, curl) * coat;
		vec3 nacre = mix(gilt, pearl, 0.34 + 0.44 * fleck);
		color += nacre * coat * (lip * (0.39 + 0.47 * sun) + 0.14 * plates);
		color += (0.073 + 0.26 * glint) * gilt * edge;
		float cheek = abs(UV.x + 0.17 * abs(resting.y) - 0.284);
		color *= 1.0 - 0.38 * exp(-cheek * 178.0);
		color += pearl * (0.26 * exp(-abs(cheek - 0.012) * 263.0) + rim * 0.38 + glint * 0.53 + 0.21 * second);
		color += 0.74 * vec3(1.0, 0.81, 0.388) * smoothstep(0.868, 0.949, freckle);
	} else if (part == 1.0) {
		float f = 86.2 * UV.y + 1.47 * sin(5.0 * UV.x);
		float rib = 0.5 + 0.5 * cos(f);
		float split = 0.5 + 0.5 * sin(f * 1.97 + UV.x * 4.71);
		float fringe = smoothstep(0.54, 0.97, UV.x + 0.074 * sin(f * 0.44));
		float streak = 0.5 + 0.5 * cos(15.7 * UV.y + 2.11 * UV.x);
		color = mix(dark, gilt, 0.1 + 0.39 * rib + 0.22 * sun + 0.26 * streak);
		color = mix(color, pearl, 0.52 * fringe + 0.33 * pow(rib, 6.0) + 0.14 * split);
		color += 0.21 * glint + rim * gilt * 0.32;
		color = mix(color, vec3(1.0, 0.83, 0.44), 0.73 * smoothstep(0.955, 1.0, UV.x) * rib);
	} else if (part == 2.0) {
		color = dark * 0.25;
	} else if (part == 3.0) {
		color = vec3(1.0, 0.81, 0.314) * (0.34 + sun * 0.72 + 0.54 * rim + 0.082 * sin(94.0 * UV.y));
	} else if (part == 4.0) {
		color = vec3(0.01, 0.007, 0.01) + glint * 0.43;
	} else if (part == 5.0) {
		color = vec3(1.0);
	} else if (part == 6.0) {
		color = pearl;
	} else {
		color = mix(dark, gilt, sun);
	}
	float net = caustics(local.xy + 0.047 * local.z, phase);
	color += pearl * net * 0.33;
	color += gilt * (flare + 0.08) * 0.104;
	ALBEDO = color;
}
