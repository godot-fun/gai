shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

uniform vec4 cycle; // presence, rotation direction, locked, pressure
uniform vec3 axle;
uniform float rail_radius;
uniform vec4 latch; // pin, jade clasp, seconds from clasp, slide stroke
uniform vec4 arrest_cue; // seconds from contact, inward travel, seconds from ignition, flash

varying flat vec4 state;
varying flat float finish;
varying float occlusion;
varying vec3 local;
varying vec3 seat;

void vertex() {
	finish = round(UV2.x);
	occlusion = UV2.y;
	state = INSTANCE_CUSTOM;
	local = VERTEX;
	seat = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - axle;
}

// Broad silk softboxes, a black flag between them, and the narrow edge
// of the furnace. As a plate rolls, its bevel sweeps across all three.
float strip(float d, float width, float roll) {
	return 1.0 - smoothstep(width, width + roll, abs(d));
}

vec3 workshop(vec3 r, vec3 tint, float quality) {
	float flag = r.x + 0.417 * r.y - 0.19 * r.z;
	float window = r.y - 0.173 * r.x + 0.20 * r.z;
	float key = strip(window - 0.513, 0.049, 0.26);
	float blade = strip(flag + 0.274, 0.012, 0.063);
	float horizon = strip(window + 0.32, 0.115, 0.123);
	float gobo = strip(flag - 0.38, 0.052, 0.153);
	float kick = sparkle(r, vec3(-0.69, 0.72, 0.4), 19.0) + sparkle(r, vec3(0.81,-0.31,0.58), 31.0);
	vec3 zenith = vec3(0.61, 0.831, 1.0) * (0.096 + 0.89 * key + 0.63 * blade);
	vec3 bounce = vec3(1.0, 0.634, 0.272) * (horizon * 0.91 + 0.76 * kick);
	return (tint * (zenith + bounce) * 0.81 + (0.28 * key + 0.61 * blade + 0.41 * kick)) * quality * (1.0 - 0.83 * gobo);
}

// A crown of fourteen facets over a deeper pavilion. Use the actual
// lathed normals for the surface reflection and the local table for the
// internal return. The two half-stones on the cams share a single table.
vec3 gemstone(vec3 n, vec3 r, vec2 p, float kind, float energy) {
	bool diamond = kind == 12.0;
	float rho = diamond ? abs(p.x) + abs(p.y) : length(p);
	float a = atan(p.y, p.x + 0.00001);
	float sector = diamond ? 8.0 : 14.0;
	float side = cos(sector * a);
	float cut = 0.5 + 0.5 * cos(sector * a + 4.36 * rho + r.y * 2.0);
	float ring = smoothstep(0.27, 0.67, rho) * (1.0 - smoothstep(0.83, 1.02, rho));
	float band = 0.5 + 0.5 * cos(floor(a * sector / TAU) * 2.39 + 0.88 * r.x);
	vec3 fire = kind == 10.0 ? vec3(1.0, 0.036, 0.028) : vec3(0.028, 0.944, 0.764);
	float leak = ring * (0.31 + 0.47 * max(0.0, side) + 0.21 * band);
	vec3 stone = fire * (0.25 + 0.14 * n.y + 0.16 * cut + leak + 0.37 * energy);
	stone += mix(fire, vec3(1.0), 0.31) * ring * cut * cut * (0.25 + 0.62 * band);
	stone += fire * pow(max(0.0, p.x - p.y) * 0.61, 3.0);
	float glaze = length((p - vec2(-0.232, 0.37) + 0.133 * r.xy) * vec2(0.658, 1.45));
	float glint = 0.53 * exp(-glaze * 4.1) + 1.7 * exp(-glaze * glaze * 74.0);
	glint += 0.19 * ring * pow(cut, 8.0) + 0.74 * sparkle(r, vec3(-0.53, 0.72, 0.41), 51.0);
	if (diamond) {
		stone *= 0.79 + 0.38 * sign(p.x + p.y) + 0.18 * side;
		stone += fire * (0.64 * latch.y + 0.36 * exp(-rho * 2.7));
		glint += 0.63 * strip(p.y - 0.37 * p.x + 6.53 * latch.z, 0.033, 0.21);
	}
	return stone + vec3(0.91, 0.989, 1.0) * glint;
}

void fragment() {
	// Mask each train at the slot in its own moving rail. A scale slides
	// out from its hinge. Only an interrupted exposure uses stippling.
	if (state.x < 0.0001 || cycle.x < 0.0001) { discard; }
	if (cycle.x < 0.999 && cycle.x < hash21(floor(UV * 317.0))) { discard; }
	float slit = 1.0;
	if (state.x < 0.99999) {
		float cut = clamp(0.5 + local.y * 0.47, 0.0, 1.0);
		if (state.w == 2.0) { cut = abs(length(seat.xy) - rail_radius) / 1.61; }
		if (state.w == 3.0) {
			float drop = clamp((0.17 - local.y) / 1.71, 0.0, 1.0);
			cut = 0.24 * drop + 0.76 * abs(local.x) / 3.31;
		}
		if (state.w == 4.0) { cut = local.z; }
		if (state.w == 5.0 || state.w == -1.0) {
			float a = atan(seat.y, seat.x + 0.000001);
			cut = abs(fract(a * (9.0 / TAU) + 0.75) - 0.5) * 2.0;
		}
		slit = state.x - cut;
		if (slit < 0.0) { discard; }
	}
	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	float ao = occlusion * occlusion;
	float f = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float face = max(0.0, dot(n, normalize(vec3(-0.53, 0.744, 0.625))));
	float sky = 0.5 + 0.5 * dot(n, normalize(vec3(0.51, 0.65, -0.21)));
	float radius = length(seat.xy);
	float t = strike_light.z;
	float energy = clamp(state.y, 0.0, 1.0);
	float station = state.z * 9.0 - 4.5;
	float tone = stone_noise(17.0 * UV + 0.33 * local.z);
	float lathe = length(UV);
	float footprint = max(fwidth(lathe), 0.0001);
	float grain = stone_noise(vec2(lathe * 324.0, UV.y * 6.3)) - 0.5;
	float grain2 = stone_noise(UV * vec2(14.0, 148.0)) - 0.5;
	float brush = (0.143 * grain + 0.098 * grain2) * (1.0 - smoothstep(0.002, 0.013, footprint));
	float key = 0.26 + 0.48 * face + 0.157 * sky + 0.26 * tone + brush;
	float plane = 0.58 + 0.42 * cos(1.73 * local.x + 1.31 * local.y + 7.1 * r.y + 5.77 * r.x);
	float phase = clamp(latch.z, -0.7, 0.69);
	float sweep = seat.x * 0.31 + 0.24 * seat.y + 0.073 * seat.z - cycle.y * (1.56 + t * 9.1 + phase * 1.984);
	float glint = strip(sweep, 0.032, 0.387);
	float sparkle_at_edge = 0.41 * pow(f, 2.0) + 0.317 * glint;
	vec3 gold = vec3(1.0, 0.649, 0.224);
	vec3 copper = vec3(0.627, 0.28, 0.092);
	vec3 steel = vec3(0.624, 0.794, 0.87);
	vec3 ivory = vec3(1.0, 0.882, 0.533);
	vec3 jade = vec3(0.031, 0.766, 0.641);
	vec3 pigment = gold;
	float quality = 0.96;
	if (finish == 1.0) { pigment = copper; quality = 0.81; }
	if (finish == 2.0) { pigment = steel; }
	if (finish == 3.0) { pigment = vec3(0.063, 0.147, 0.229); quality = 0.49; }
	if (finish == 4.0) { pigment = vec3(0.018, 0.208, 0.202); quality = 0.66; }
	if (finish == 5.0) { pigment = ivory; quality = 0.85; }
	float temper = (0.386 + 0.648 * plane) * key;
	vec3 light = workshop(r, pigment, quality);
	// Two long reflected strips break across a bevel, then wind along
	// the machined face as it turns through the studio.
	float spec = dot(r.xy, vec2(0.89, -0.526)) + dot(seat.xy, vec2(0.047, -0.032));
	spec += 0.251 * sin(t * 4.6 + phase * 2.57 + 0.153) + 0.14 * brush;
	float razor = strip(spec - 0.044, 0.0028, 0.017) + 0.36 * strip(spec - 0.074, 0.003, 0.005);
	float box = 0.486 * strip(spec - 0.071, 0.029, 0.076) + 0.62 * razor;
	float accent = strip(r.y + r.x * 0.221 - 0.54 + 0.173 * sin(sweep), 0.052, 0.278);
	float film = (0.19 + 0.67 * plane) * quality * ao;
	vec3 color = pigment * temper + light * (0.314 + 0.224 * plane);
	color += film * (mix(pigment, vec3(1.0), 0.543) * box + vec3(0.87, 0.93, 1.0) * accent);
	if (finish == 6.0 || finish == 7.0) {
		vec3 stone = finish == 6.0 ? vec3(1.0, 0.041, 0.019) : jade;
		float facet = 0.5 + 0.5 * cos(8.1 * r.x + 13.5 * r.y + local.y * 9.61);
		float fire = pow(max(0.0, dot(r, normalize(vec3(-0.59, 0.73, 0.38)))), 14.0);
		color = stone * (0.275 + 0.65 * facet + 0.59 * (1.0 - face)) + vec3(1.0, 0.982, 0.821) * 1.55 * fire;
		color += 0.22 * light + stone * (2.1 * energy + cycle.z * 0.36);
	}
	if (finish == 8.0) { color = vec3(0.009, 0.017, 0.023) + light * 0.031; }
	if (finish == 9.0) { color = mix(jade, ivory, 0.23) * (0.67 + 0.73 * cycle.z + 1.4 * energy); }
	if (finish >= 10.0) {
		vec2 table = finish == 12.0 ? (local.xy - vec2(0.866, 0.0)) / vec2(0.249, 0.258) : UV;
		color = gemstone(n, r, table, finish, energy);
	}
	vec3 rim = mix(pigment, vec3(1.0, 0.926, 0.71), 0.78);
	color = color * (0.11 + 0.91 * ao) + rim * sparkle_at_edge * ao;
	vec3 current = mix(vec3(0.23, 0.94, 1.0), vec3(1.0, 0.592, 0.131), 0.5 + 0.5 * cycle.y * sign(station));
	color *= 1.0 - eclipse() * 0.37;
	float shine = (0.32 + 0.68 * face) * ao;
	// A reflection inside the alternating hinge barrels follows the
	// nose of the real pin, in local mill coordinates.
	if (state.w == 1.0) {
		float y = local.y * sign(station);
		float nose = 1.954 * (1.0 - latch.x) - 1.043;
		float line = exp(-6.13 * abs(y - nose)) * smoothstep(0.0, 0.127, latch.x);
		float body = 1.0 - smoothstep(0.15, 0.727, abs(local.x));
		float lamp = smoothstep(0.156, 0.217, local.z) * smoothstep(-0.021, 0.034, y - nose);
		color += vec3(0.299, 1.0, 0.97) * body * (line * 0.86 + 0.21 * lamp);
	}
	color += current * shine * (0.196 * energy + 0.233 * arrest() + 0.213 * cycle.w);
	vec2 echo = reflection_at(radius, station);
	// A plate crossing the pressure front turns its face away from the
	// light. Only the bevel and the walls facing the hub catch the flash.
	float pressure = 1.0;
	if (state.w < -0.5 || state.w >= 6.0) {
		float lift = smoothstep(0.0064, 0.026, t);
		pressure = state.w < -0.5 ? 0.13 : 0.27;
		vec3 source = vec3(0.0, 0.0, 0.45 + 1.65 * cycle.w);
		vec3 incident = normalize(mat3(VIEW_MATRIX) * (source - seat));
		float side = max(0.0, dot(incident, n));
		float facing = max(0.0, dot(incident, r));
		float bevel = smoothstep(0.956, 0.995, occlusion);
		float edge = bevel * (0.22 + 0.85 * side + 0.82 * f * f);
		float rim_light = 1.43 * pow(facing, 8.0) + 1.124 * side + 1.24 * edge;
		vec3 plasma = mix(vec3(0.079, 0.667, 1.0), vec3(1.0, 0.398, 0.072), smoothstep(-0.48, 0.48, seat.x * cycle.y));
		vec3 specular = mix(plasma, vec3(1.0, 0.974, 0.84), 0.42 * side + 0.31 * bevel);
		float shine_through = finish == 9.0 || finish == 7.0 ? 0.64 : 0.0;
		float sweep_out = strip(radius - 3.71 - 0.15 * seat.z, 0.004, 0.19);
		color *= 1.0 - lift * (0.692 - 0.42 * shine_through);
		color += lift * (specular * rim_light + plasma * shine_through + ivory * sweep_out * (0.18 + 0.79 * bevel));
	}
	color += (ivory * echo.x + current * echo.y + gold * strike_light.y) * shine * pressure;
	// The reflected hammer blow travels from the nine shoulders to
	// the outer springs. Its return has the same radius as the intake.
	float dt = arrest_cue.x;
	float drain = arrest_cue.y;
	float fired = arrest_cue.z;
	if (dt > -0.41 && fired < 0.24) {
		vec3 tint = mix(vec3(0.084, 0.772, 1.0), vec3(1.0, 0.414, 0.057), smoothstep(-0.65, 0.65, cycle.y * seat.x));
		vec3 hot = mix(tint, vec3(1.0, 0.988, 0.88), 0.61);
		float arm = smoothstep(-0.41, -0.184, dt) * (1.0 - smoothstep(0.133, 0.312, dt));
		if (state.w == 6.0) {
			float nose = smoothstep(0.33, 0.62, local.y);
			float groove = finish == 9.0 ? 1.0 : 0.0;
			float sweep_in = strip(local.y - 0.41 - (dt + 0.127) * 7.83, 0.013, 0.157);
			float face_light = 0.36 * nose + 0.11 + 0.75 * sweep_in;
			color += arm * (hot * shine * face_light + tint * (0.21 * nose + groove) * (1.01 + latch.w));
			color += arm * 0.37 * latch.w * ivory * (1.0 - n.z * n.z);
		} else if (state.w == 5.0) {
			float banks = smoothstep(1.87, 2.04, radius);
			color += arm * banks * (0.36 * shine * gold + 0.221 * hot * (1.0 - n.z * n.z));
			color *= 1.0 - arm * (1.0 - banks) * 0.271;
		}
		float speed = max(dt, 0.0);
		float wave = radius - (2.47 + 7.13 * (1.0 - exp(-6.7 * speed)));
		float hot_edge = 0.65 * strip(wave, 0.042, 0.411) + 0.48 * exp(-1.91 * abs(wave));
		hot_edge *= smoothstep(0.0, 0.017, dt) * (1.0 - smoothstep(0.246, 0.411, dt));
		float inward = radius - (1.0 - drain) * 9.442;
		float reverse = (0.75 * exp(-abs(inward) * 1.824) + 0.43 * strip(inward, 0.007, 0.172));
		reverse *= smoothstep(0.01, 0.11, drain) * (1.0 - smoothstep(0.9, 1.0, drain));
		float blast = radius - 127.0 * fired;
		float head = 1.32 * exp(-0.8 * abs(blast)) * smoothstep(0.0, 0.018, fired);
		color += (hot_edge + reverse + head) * mix(tint, hot, shine) * (0.17 + shine * 0.97) * pressure;
	}
	float glimmer = smoothstep(0.00011, 0.002, fwidth(slit));
	color += mix(ivory, current, 0.54) * 0.68 * exp(-112.0 * slit) * glimmer;
	float peak = max(color.r, max(color.g, color.b));
	float shoulder = 0.826 + 0.174 * (1.0 - exp(-5.7 * max(0.0, peak - 0.826)));
	ALBEDO = color * min(1.0, shoulder / max(peak, 0.001));
}
