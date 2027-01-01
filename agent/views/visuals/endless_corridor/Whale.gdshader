shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Fluke.gdshaderinc"
#include "Ocean.gdshaderinc"

uniform bool marine;
varying vec3 world_point;
varying vec3 skin_point;
varying vec3 facing;
varying vec3 observer;
varying flat float small;

void vertex() {
	small = float(marine ? INSTANCE_ID : INSTANCE_ID / 2);
	skin_point = vec3(0.45 - VERTEX.x, VERTEX.y, abs(VERTEX.z));
	float u = skin_point.x;
	float time = beat_time(swim_time, small);
	vec3 n = NORMAL;
	// A slow vertical travelling wave grows towards the tailstock. The
	// broad flukes pitch at the end of the stroke, leading the next beat.
	if (UV.x > 0.5 && UV.x < 1.5) {
		float side = sign(VERTEX.z);
		float beat = (0.026 + 0.218 * sin(time * 0.77 - UV.y * 1.28 + 0.52 * side)) * side;
		vec2 shoulder = vec2(-0.029, side * 0.074);
		VERTEX.yz = shoulder + turn(beat) * (VERTEX.yz - shoulder);
		n.yz = turn(beat) * n.yz;
	}
	if ((UV.x > 1.5 && UV.x < 2.5) || (UV.x < 0.5 && u >= 0.93)) {
		VERTEX = fluke(VERTEX, time);
		n.xy = blade_angle(time) * n.xy;
		n.yz = turn(-0.26) * n.yz;
	} else {
		float q = clamp((u - 0.37) / 0.56, 0.0, 1.0);
		float phase = time - 2.2 * q;
		float stroke = 0.085 * q * q * sin(phase);
		float slope = 0.304 * q * sin(phase) - 0.334 * q * q * cos(phase);
		n.xy = turn(-atan(slope)) * n.xy;
		VERTEX.y += stroke + 0.011 * sin(time - 3.0 * u);
		VERTEX.z += 0.028 * q * sin(time * 0.82 - q * 2.05);
		mat2 roll = turn(-0.26 * q * q);
		VERTEX.yz = roll * VERTEX.yz;
		n.yz = roll * n.yz;
	}
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_point = world;
	vec3 eye = CAMERA_POSITION_WORLD - world;
	vec4 clip = PROJECTION_MATRIX * vec4(-eye, 1.0);
	clip.xy += (horizon - 0.5) * 2.0 * clip.w;
	POSITION = marine ? PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0)) : clip;
	vec3 reflection = vec3(1.0, marine || INSTANCE_ID % 2 == 0 ? 1.0 : -1.0, 1.0);
	facing = (mat3(MODEL_MATRIX) * n) * reflection;
	observer = eye * reflection;
}

float stars(vec2 uv, float density) {
	vec2 st = uv * density;
	vec2 id = floor(st);
	vec3 seed = fract(id.xyx * vec3(0.1671, 0.103, 0.1211));
	seed += dot(seed, seed.yzx + 31.137);
	seed = fract((seed.xxy + seed.yzz) * seed.zyx);
	vec2 d = fract(st) - 0.2 - seed.xy * 0.60;
	float r = length(d);
	float spark = 0.75 + 0.25 * sin(clock * 2.15 + 43.0 * seed.z);
	return smoothstep(0.44, 0.97, seed.z) * spark * (exp(-r*r * 154.0) + 0.29 * exp(-r*9.0));
}

// The outer lid, amber iris, pupil and two reflections all travel with
// the flank. Let the bright catchlight survive when the calf is small.
vec3 eye_light(vec3 skin, vec2 pos) {
	vec2 p = (pos - vec2(0.255, -0.010)) * vec2(94.0, 118.0);
	float radius = length(p);
	float aa = clamp(fwidth(radius), 0.035, 0.34);
	if (radius < 3.8) {
		vec3 ink = vec3(0.008, 0.021, 0.067);
		float lid = length(vec2(p.x * 0.81, p.y - 0.07 * p.x));
		skin = mix(skin, ink, 0.79 * (1.0 - smoothstep(0.90, 2.4, lid)));
		skin += vec3(0.16, 0.51, 0.66) * exp(-abs(lid - 1.16) * 7.1) * smoothstep(-0.7, 1.0, p.y);
		float fibres = 0.89 + 0.048 * cos(atan(p.y, p.x + 0.000001) * 17.0);
		vec3 iris = mix(vec3(1.0, 0.63, 0.123), vec3(0.20, 0.068, 0.029), smoothstep(-0.91, 0.69, p.y));
		iris *= fibres * (0.74 + exp(-abs(radius - 0.65) * 9.0) * 0.68);
		iris = mix(ink, iris, smoothstep(0.51 - aa, 0.51 + aa, radius));
		iris += vec3(0.096, 0.27, 0.46) * smoothstep(0.18, 0.94, p.y);
		skin = mix(skin, iris, 1.0 - smoothstep(0.86 - aa, 0.86 + aa, radius));
		float shine = length(p + vec2(0.24, -0.32));
		float glint = length(p + vec2(-0.32, -0.19));
		skin += vec3(1.35, 1.48, 1.55) * (exp(-shine * shine * 27.0) + 0.63 * exp(-glint * glint * 71.0));
	}
	return skin;
}

// Irregular raised rosettes near the upper lip and on the leading
// edges of the flippers. Shade the bumps in the local skin frame.
vec3 rosettes(vec3 skin, vec2 p, float strength) {
	vec2 id = floor(p);
	vec3 seed = sea_random(id.x + 42.73 * id.y);
	vec2 uv = fract(p) - 0.38 - 0.24 * seed.xy;
	float r = length(uv);
	float size = 0.052 + 0.082 * seed.z;
	float bump = 1.0 - smoothstep(size * 0.62, size + 0.044, r);
	float ring = exp(-abs(r - size) * 31.0);
	float light = smoothstep(-0.069, 0.19, uv.y - 0.64 * uv.x);
	skin *= 1.0 - 0.28 * strength * bump * (1.0 - light);
	return skin + vec3(0.66, 0.91, 0.96) * strength * (ring * 0.14 + bump * (light * 0.63 + 0.05));
}

void fragment() {
	float u = skin_point.x;
	float y = skin_point.y;
	float z = skin_point.z;
	vec3 n = normalize(facing);
	vec3 v = normalize(observer);
	float fresnel = pow(clamp(1.0 - abs(dot(v, n)), 0.0, 1.0), 2.3);
	vec2 uv = vec2(u, y + z * 0.58);
	float sea = texture(grain, uv * 0.32).r;
	float flow = texture(grain, uv * vec2(0.59, 1.24) + 0.073 * sea).r;
	float fine = texture(grain, uv * 4.7 + 0.038 * flow).r;
	float light = max(0.0, dot(n, normalize(vec3(-0.41, 0.88, 0.23))));
	float under = max(0.0, dot(n, normalize(vec3(0.45, -0.83, -0.32))));
	vec3 purple = day ? vec3(0.12, 0.22, 0.40) : vec3(0.12, 0.068, 0.28);
	vec3 teal = day ? vec3(0.04, 0.51, 0.65) : vec3(0.035, 0.54, 0.68);
	vec3 ink = vec3(0.019, 0.045, 0.123);
	vec3 blue = mix(purple, teal, smoothstep(0.35, 0.69, 0.59 * sea + 0.41 * flow));
	vec3 skin = mix(ink, blue, 0.4 + light * 0.81);
	float marbling = smoothstep(0.38, 0.71, sea * 0.54 + 0.46 * flow);
	skin += vec3(0.16, 0.44, 0.52) * marbling * marbling * (0.24 + 0.8 * light);
	skin *= 0.78 + 0.37 * fine;
	float lip = 0.025 - 0.050 * smoothstep(0.012, 0.275, u);
	float jaw = (1.0 - smoothstep(0.228, 0.286, u));
	float belly_line = mix(-0.044 + 0.076 * smoothstep(0.32, 1.0, u) + 0.021 * (flow - 0.5), lip, jaw);
	float belly = 1.0 - smoothstep(-0.005, 0.012, y - belly_line);
	vec3 pearl = day ? vec3(0.94, 0.89, 0.73) : vec3(0.58, 0.93, 0.96);
	vec3 underside = mix(vec3(0.12, 0.31, 0.47), pearl, 0.25 + under * 0.73 + flow * 0.20);
	// Ventral grooves spread across the pleated throat and taper at the belly.
	float lines = atan(y - lip, z + 0.002) * 39.0;
	float pleats = (0.5 + 0.5 * cos(lines + 0.89 * flow)) * (1.0 - smoothstep(0.29, 0.62, u));
	pleats *= 1.0 - smoothstep(1.1, 3.0, fwidth(lines));
	underside *= 1.01 + 0.084 * fine - 0.24 * pleats - 0.071 * pow(pleats, 6.0);
	if (UV.x > 0.5) {
		belly = (1.0 - smoothstep(-0.5, 0.13, n.y)) * 0.74;
		if (UV.x < 1.5) {
			belly = mix(belly, 0.79, smoothstep(0.52, 0.92, UV.y + fine * 0.18));
		}
	}
	skin = mix(skin, underside, belly);
	float field = stars(uv, 36.0) + 0.76 * stars(uv, 93.0);
	vec3 opal = mix(vec3(0.29, 0.97, 1.0), beacon(), 0.18);
	skin += (0.43 + 0.48 * flow + light * 0.24) * field * mix(opal, pearl, sea) * (1.0 - 0.72 * belly);
	if (UV.x > 0.5 && UV.x < 1.5) {
		vec2 spots = vec2(UV.y * 22.0, (u - 0.24 * UV.y * UV.y) * 56.0);
		float mottled = smoothstep(0.44, 0.72, fine) * smoothstep(0.02, 0.34, UV.y);
		skin = rosettes(skin, spots, 0.53 * mottled);
		skin += pearl * mottled * 0.14;
	} else if (UV.x < 0.5) {
		// A winding chain of amber stars follows the lateral line. The
		// irregular stations stay attached to the skin during a tail beat.
		float station = u * 19.0;
		float id = floor(station);
		float a = 0.033 + 0.013 * sin(id * 1.86) + 0.010 * sin(id * 0.85);
		float b = 0.033 + 0.013 * sin((id + 1.0) * 1.86) + 0.010 * sin((id + 1.0) * 0.85);
		float line = abs(y - mix(a, b, fract(station)));
		float r = length(vec2(fract(station + 0.5) - 0.5, line * 19.0));
		float size = 0.046 + 0.019 * cos(2.0 * id);
		float pin = exp(-r * 12.0) + (1.0 - smoothstep(size, size + 0.037, r));
		float chart = smoothstep(0.225, 0.32, u) * (1.0 - smoothstep(0.66, 0.752, u));
		float gleam = pulse(u * 32.0);
		vec3 starlight = mix(vec3(1.0, 0.73, 0.34), beacon(), gleam);
		skin += starlight * (1.05 + 1.65 * gleam) * chart * (0.94 * pin + 0.33 * exp(-line * 720.0));
		float spots = smoothstep(0.004, 0.012, y - lip) * (1.0 - smoothstep(0.026, 0.060, y - lip));
		skin = rosettes(skin, vec2(u * 54.0, (y - lip) * 61.0), 0.64 * spots * (1.0 - smoothstep(0.125, 0.24, u)));
		float mouth = abs(y - lip);
		skin = mix(skin, ink, jaw * (1.0 - smoothstep(0.0007, 0.0034, mouth)));
		skin += jaw * opal * exp(-abs(y - lip - 0.0036) * 527.0) * (0.20 + 0.21 * flow);
		skin = eye_light(skin, vec2(u, y));
	}
	vec3 edge = mix(opal, vec3(1.0, 0.74, 0.39), clamp(-n.y, 0.0, 1.0));
	skin += edge * fresnel * (day ? 0.58 : 1.29);
	skin += opal * pow(light, 6.0) * 0.28;
	ALBEDO = mix(skin, mist_color(), 0.047 + 0.078 * small);
	if (marine) {
		vec2 plane = world_point.xz + world_point.y * vec2(0.36, -0.29);
		float wavering = caustic(plane * 0.039 + world_point.xy * vec2(0.007, -0.022), dive_time);
		skin *= vec3(0.71, 0.92, 1.0) * (0.80 + 0.13 * flow);
		skin += ocean_light() * wavering * (0.038 + 0.51 * max(n.y, 0.0));
		skin += opal * fresnel * 0.21;
		skin -= max(vec3(0.0), skin - 0.86) * 0.41;
		skin += fresnel * vec3(0.08, 0.19, 0.31);
		skin += vec3(1.0, 0.56, 0.22) * smoothstep(0.0, 0.5, skin.r - skin.b) * 0.46;
		ALBEDO = through_water(skin, -observer);
	}
}
