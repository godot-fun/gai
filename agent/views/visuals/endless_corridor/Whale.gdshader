shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Fluke.gdshaderinc"

varying vec3 skin_point;
varying vec3 facing;
varying vec3 observer;
varying flat float small;

void vertex() {
	small = float(INSTANCE_ID / 2);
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
	if (UV.x > 1.5 && UV.x < 2.5) {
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
	vec3 eye = CAMERA_POSITION_WORLD - world;
	vec4 clip = PROJECTION_MATRIX * vec4(-eye, 1.0);
	clip.xy += (horizon - 0.5) * 2.0 * clip.w;
	POSITION = clip;
	vec3 reflection = vec3(1.0, INSTANCE_ID % 2 == 0 ? 1.0 : -1.0, 1.0);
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
	skin *= 0.84 + 0.32 * fine;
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
	underside *= 0.96 + 0.09 * fine - 0.24 * pleats;
	if (UV.x > 0.5) {
		belly = (1.0 - smoothstep(-0.5, 0.13, n.y)) * 0.74;
		if (UV.x < 1.5) {
			belly = mix(belly, 1.0, smoothstep(0.52, 0.85, UV.y + fine * 0.19));
		}
	}
	skin = mix(skin, underside, belly);
	float field = stars(uv, 36.0) + 0.76 * stars(uv, 93.0);
	vec3 opal = mix(vec3(0.29, 0.97, 1.0), beacon(), 0.18);
	skin += (0.43 + 0.48 * flow + light * 0.24) * field * mix(opal, pearl, sea) * (1.0 - 0.72 * belly);
	if (UV.x < 0.5) {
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
		skin += starlight * (1.0 + 1.65 * gleam) * chart * (0.76 * pin + 0.33 * exp(-line * 720.0));
		float mouth = abs(y - lip);
		skin = mix(skin, ink, jaw * (1.0 - smoothstep(0.001, 0.004, mouth)));
		skin += jaw * opal * (1.0 - smoothstep(0.001, 0.003, abs(y - lip - 0.004))) * 0.51;
		vec2 eye_uv = (vec2(u, y) - vec2(0.255, -0.010)) * vec2(0.80, 1.0);
		float eye = length(eye_uv);
		skin *= 1.0 - exp(-eye * 60.0) * 0.91;
		skin += vec3(1.0, 0.65, 0.20) * exp(-abs(eye - 0.0058) * 636.0);
		skin = mix(skin, ink, 1.0 - smoothstep(0.0038, 0.0055, eye));
		skin += vec3(1.4) * exp(-length(eye_uv - vec2(-0.0014, 0.0015)) * 510.0);
	}
	vec3 edge = mix(opal, vec3(1.0, 0.74, 0.39), clamp(-n.y, 0.0, 1.0));
	skin += edge * fresnel * (day ? 0.58 : 1.29);
	skin += opal * pow(light, 6.0) * 0.28;
	ALBEDO = mix(skin, mist_color(), 0.047 + 0.078 * small);
}
