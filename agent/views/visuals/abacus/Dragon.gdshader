shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

uniform sampler2D spine : filter_linear, repeat_disable;
uniform bool jade;
uniform float phase;
// Draw, roar, recoil and signed distance into the close pass.
uniform vec4 action;
uniform vec3 grip;
uniform float breath;
uniform float flare;
uniform float reveal;
uniform float failure;
uniform vec3 pearl;
varying vec3 world;
varying float along;
varying float front;
varying vec3 bind_pose;
varying flat float part;

mat2 hinge(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

// Curl the four digits in sequence, unfold the elbow and finally rotate
// the whole chain at the shoulder. The opposite side trails the stroke.
vec3 swing(vec3 value, vec3 axis, float a) {
	return value * cos(a) + cross(axis, value) * sin(a) + axis * dot(axis, value) * (1.0 - cos(a));
}

void grasp(inout vec3 p, inout vec3 n, float joint, vec2 weights, mat3 frame) {
	bool hind = joint > 5.0;
	float flank = sign(joint - (hind ? 7.41 : 2.84));
	float gait = phase * 1.81 + joint * 1.36 + flank;
	float draw = action.x * (1.0 - action.y);
	float reach = action.y * (0.88 + 0.12 * flank) + abs(action.w) * 0.56;
	float counter = hind ? -0.63 : 1.0;
	vec2 elbow = vec2(hind ? 0.24 : -0.31, -0.408);
	vec2 paw = vec2((hind ? -0.14 : 0.18) - 0.12 * flank, -0.798 + 0.066 * flank);
	float digit = round(weights.y * 255.0);
	if (digit > 0.5) {
		float fan = digit - 2.5;
		mat2 claw = hinge(0.23 * reach * fan - 0.33 * draw * fan + 0.19 * sin(gait - digit * 0.52));
		p.xy = claw * (p.xy - paw) + paw;
		n.xy = claw * n.xy;
		mat2 curl = hinge(flank * (0.29 * draw - 0.43 * reach + 0.16 * sin(gait + fan)));
		vec2 pivot = vec2(paw.y, 0.548 * flank);
		p.yz = curl * (p.yz - pivot) + pivot;
		n.yz = curl * n.yz;
	}
	mat2 lower = hinge(weights.x * counter * (0.21 * sin(gait - 1.37) + 0.41 * draw - 0.68 * reach + action.z * 0.38));
	p.xy = lower * (p.xy - elbow) + elbow;
	n.xy = lower * n.xy;
	mat2 shoulder = hinge(0.29 * sin(gait) + counter * (0.97 * reach - 0.65 * draw - 0.41 * action.z - 0.09 * breath));
	p.xy = shoulder * (p.xy + vec2(0.0, 0.038)) - vec2(0.0, 0.038);
	n.xy = shoulder * n.xy;
	mat2 spread = hinge(-flank * (0.28 * reach + 0.16 * cos(gait)));
	vec2 socket = vec2(-0.038, 0.208 * flank);
	p.yz = spread * (p.yz - socket) + socket;
	n.yz = spread * n.yz;
	if (!hind && action.y > 0.0) {
		// Solve the shoulder swing from the articulated wrist to the grip
		// direction, retaining the distinct depth of the left and right paws.
		vec3 pivot = vec3(0.0, socket);
		vec2 hand = lower * (paw - elbow) + elbow;
		vec3 arm = vec3(shoulder * (hand - pivot.xy), 0.34 * flank);
		arm.yz = spread * arm.yz;
		arm = normalize(arm);
		vec3 reach_dir = vec3(hinge(flank * 0.32) * grip.xy, grip.z);
		// Use the sine of the shoulder angle as the lever arm. As a
		// target passes directly behind the socket, the torque vanishes
		// and the paw draws in before it can reach around the other side.
		vec3 goal = normalize(transpose(frame) * reach_dir + vec3(0.17 * flank, -0.12, 0.41 * flank));
		vec3 axis = cross(arm, goal);
		float bend = 1.0 - dot(arm, goal);
		float torque = 1.0 + bend * (0.36 + 0.215 * bend);
		float angle = length(axis) * torque * 0.84 * action.y * (1.0 - 0.86 * action.z);
		axis /= max(length(axis), 0.00001);
		float extension = mix(0.29 + 0.11 * flank, -0.34, smoothstep(1.47, 1.95, bend));
		p = pivot + swing(p - pivot, axis, angle) * (1.0 + extension * action.y * (1.0 - action.z));
		n = swing(n, axis, angle);
	}
}

void vertex() {
	part = round(COLOR.r * 255.0);
	along = UV2.x;
	front = -VERTEX.x;
	bind_pose = VERTEX;
	float u = (clamp(along / 14.0, 0.0, 1.0) * 127.0 + 0.5) / 128.0;
	vec4 center = textureLod(spine, vec2(u, 1.0/6.0), 0.0);
	vec3 x = normalize(textureLod(spine, vec2(u, 0.5), 0.0).xyz);
	vec3 up = textureLod(spine, vec2(u, 5.0/6.0), 0.0).xyz;
	vec3 z = normalize(cross(x, up));
	mat3 frame = mat3(x, cross(z, x), z);
	vec3 p = VERTEX + vec3(along, 0.0, 0.0);
	if (UV2.y < -2.5) {
		// A narrow blink follows the slant of the socket, pupil and catchlight.
		float beat = phase * 1.19 + sin(phase * 0.64) * 0.26;
		float blink = 0.91 * pow(max(0.0, cos(beat - 2.2)), 445.0) + breath * 0.064;
		blink *= 1.0 - 0.97 * action.y;
		p.y -= blink * (p.y - 0.069 + 0.29 * (p.x - 0.202));
		NORMAL.y /= 1.0 - blink;
	} else if (UV2.y < -1.5) {
		grasp(p, NORMAL, along, COLOR.gb, frame);
	} else if (UV2.y < -0.5) {
		float angle = -0.069 - 0.062 * sin(2.3 * phase) - 0.178 * breath;
		mat2 jaw = hinge(mix(angle, -0.65 - 0.04 * cos(phase * 17.0), action.y));
		p.xy = jaw * (p.xy + vec2(0.12, 0.08)) - vec2(0.12, 0.08);
		NORMAL.xy = jaw * NORMAL.xy;
	} else {
		float t = phase * 2.72 + VERTEX.x * 2.22 + VERTEX.z * 1.87;
		float wind = 0.39 * action.y + 0.54 * action.z + 0.22 * abs(action.w);
		float gust = sin(phase * 10.62 + VERTEX.x * 3.86 - VERTEX.z * 1.36);
		vec2 flutter = vec2(0.23 * sin(t), 0.137 * cos(t + 0.85));
		// A strand straddling z = 0 must still taper to a single point.
		vec2 spread = 2.0 * smoothstep(vec2(-0.28), vec2(0.28), p.yz) - 1.0;
		flutter += wind * (vec2(0.42 * gust, 0.0) + vec2(0.19, 0.38) * spread);
		p.yz += flutter * UV2.y;
		p.x -= wind * 0.47 * UV2.y;
	}
	world = center.xyz + frame * p * center.a;
	VERTEX = world;
	NORMAL = frame * NORMAL;
}

// Staggered rows of convex scales. Each lip catches a separate strip of light.
vec3 scales(vec2 uv) {
	vec2 q = vec2(uv.x * 4.65, uv.y * 14.0);
	float row = floor(q.y);
	q.x += 0.5 * mod(row, 2.0);
	vec2 cell = fract(q) - 0.5;
	float scallop = fract(q.x + 0.77 * cell.y * cell.y);
	float edge = 1.0 - smoothstep(0.026, 0.115, abs(scallop - 0.852));
	float relief = (0.39 + 0.61 * smoothstep(0.0, 0.77, scallop)) * (1.0 - 1.7 * cell.y * cell.y);
	return vec3(edge, relief, cell.y);
}

void fragment() {
	float distance_from_head = along;
	vec3 n = normalize(NORMAL);
	float seed = jade ? 1.34 : 0.0;
	vec3 r = reflect(-VIEW, n);
	vec3 key = normalize(vec3(-0.46, 0.88, 0.46));
	float sun = clamp(dot(n, key) * 0.57 + 0.46, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(VIEW, n), 0.0, 1.0), 2.8);
	float band = sin(world.x * 2.1 - world.y * 2.4 + phase * 0.94);
	vec3 alloy = brass(n, r, 0.93 + 0.16 * band);
	vec3 gilt = vec3(1.0, 0.787, 0.39);
	vec3 opal = vec3(0.65, 1.0, 0.924);
	vec3 pearl_color = jade ? opal : vec3(1.0, 0.81, 0.38);
	vec3 shadow = jade ? vec3(0.003, 0.065, 0.089) : vec3(0.107, 0.026, 0.012);
	vec3 glaze = jade ? vec3(0.035, 0.621, 0.563) : vec3(0.831, 0.352, 0.032);
	vec3 hide = mix(shadow, glaze, pow(sun, 1.83));
	float haze = sparkle(r, vec3(-0.54, 0.7, 0.26), 9.0);
	float window = sparkle(r, vec3(-0.46, 0.81, 0.57), 72.0);
	float fill = sparkle(r, vec3(0.93, -0.57, 0.24), 24.0);
	hide += pearl_color * (0.49 * haze + 0.74 * window + 0.38 * fill + 0.64 * rim);
	vec3 color = hide;
	if (part == 0.0) {
		vec2 cheek = vec2(bind_pose.x, bind_pose.y * 1.32);
		float dust = stone_noise(cheek * 68.0);
		float ridge = abs(0.221 - length(cheek - vec2(0.22, 0.082)));
		float accent = exp(-ridge * 63.0) * smoothstep(0.20, 0.36, abs(bind_pose.z));
		color *= 0.76 + dust * 0.19 + sun * 0.14;
		color += gilt * accent * 0.34;
	} else if (part == 1.0) {
		color = alloy * (0.78 + 0.22 * sun) + gilt * rim * 0.46;
	} else if (part == 2.0) {
		color = mix(vec3(0.38, 0.17, 0.062), vec3(1.0, 0.97, 0.812), 0.28 + 0.72 * sun);
		color *= 0.66 + 0.48 * smoothstep(0.02, 0.74, UV.x);
	} else if (part == 3.0) {
		color = vec3(0.018, 0.005, 0.015) + window * 0.27;
	} else if (part == 4.0) {
		vec2 pupil = (bind_pose.xy - vec2(0.227, 0.063)) * vec2(10.6, 13.6);
		float spokes = 0.5 + 0.5 * cos(atan(pupil.y, pupil.x + 0.0001) * 29.0);
		float lens = smoothstep(0.02, 0.43, length(pupil)) * (1.0 - smoothstep(0.64, 1.04, length(pupil)));
		vec3 iris = jade ? vec3(1.0, 0.51, 0.021) : vec3(0.026, 0.865, 0.80);
		color = iris * (0.29 + 0.56 * lens + 0.24 * spokes + 0.48 * breath);
		color += lens * (0.39 + window + 1.82 * action.y) * (jade ? gilt : opal);
	} else if (part == 5.0) {
		float comb = 0.5 + 0.5 * sin(UV.y * 72.0 + 3.0 * UV.x);
		vec3 silk = jade ? vec3(0.76, 0.98, 0.89) : vec3(1.0, 0.562, 0.122);
		color = mix(hide, silk, 0.58 * UV.x + 0.21 * sun) * (0.76 + 0.38 * comb);
		color += pearl_color * (0.23 * rim + 0.18 * band);
	} else if (part == 6.0) {
		color = vec3(0.46, 0.029, 0.024) * (0.35 + sun) * (0.31 + 0.69 * UV.x);
	} else if (part == 7.0) {
		float belly = smoothstep(0.314, 0.40, 0.5 - abs(UV.y - 0.5));
		float rib = fract(UV.x * 5.21 + 4.3 * abs(UV.y - 0.5));
		float groove = smoothstep(0.0, 0.23, rib) * (1.0 - 0.71 * smoothstep(0.79, 1.0, rib));
		color = mix(0.36 * hide, alloy * (0.28 + 0.68 * groove), belly);
		color *= smoothstep(0.0, 0.89, distance_from_head) * 0.69 + 0.31;
	} else if (part == 8.0) {
		color = vec3(0.84, 0.041, 0.006) * sun + rim * gilt + window;
	} else if (part == 9.0) {
		vec3 relief = scales(UV * vec2(1.47, 0.67));
		color = mix(hide * (0.48 + 0.66 * relief.y), alloy, (0.39 * sun + 0.22) * relief.x);
	} else if (part == 10.0) {
		// Dark recesses, polished convex faces and a fine hammered bevel.
		float layer = smoothstep(0.17, 0.59, UV.x);
		float grain = stone_noise(vec2(UV.x * 9.0 + front * 19.0, UV.y * 5.3));
		float edge = smoothstep(0.876, 0.955, UV.x);
		float fillet = exp(-abs(UV.x - 0.79) * 57.0);
		float glint = sparkle(r, vec3(0.49, 0.75, 0.46), 29.0);
		float patina = (0.86 + 0.16 * grain) * (1.0 - 0.31 * UV.y * UV.y);
		color = hide * patina * (0.36 + layer * 0.74) + pearl_color * glint * 0.67;
		color = mix(color, alloy, edge * (0.53 + 0.37 * sun));
		color += gilt * fillet * 0.27 * sun;
		color *= 0.34 + 0.66 * smoothstep(0.12, 0.94, distance_from_head);
	}
	float wave = exp(-abs(distance_from_head - 15.0 * (1.0 - flare)) * 1.15);
	vec3 to_pearl = pearl - world;
	float falloff = max(0.0, dot(normalize(to_pearl), n)) / (0.26 + dot(to_pearl, to_pearl));
	color += pearl_color * ((0.16 + 0.38 * breath) * falloff + wave * flare * (0.31 + rim));
	color = mix(color, vec3(0.82, 0.052, 0.014), failure * 0.18);
	color *= (0.88 + 0.12 * cos(distance_from_head * 1.4 + seed)) * (0.86 + 0.16 * smoothstep(-1.8, 1.2, world.z));
	// Light pours out of the mouth first. A reflected band then runs
	// back from the crown to the tail as the head is thrown clear.
	float draw = eclipse();
	float head = exp(-along * 0.77);
	vec3 throat = jade ? vec3(0.036, 0.74, 0.98) : vec3(1.0, 0.264, 0.011);
	float muzzle = smoothstep(-0.17, 0.84, bind_pose.x);
	float jaw = 1.0 - smoothstep(-0.14, 0.131, bind_pose.y);
	float beam = strike_light.x * action.y * muzzle;
	float face = max(0.0, dot(n, normalize(vec3(-world.xy, -0.62))));
	float gleam = max(0.0, dot(r, normalize(vec3(-world.xy, 1.32))));
	float pulse = exp(-abs(16.8 * (strike_light.z - 0.118) - along) * 0.94);
	pulse *= smoothstep(0.021, 0.116, strike_light.z) * strike_light.w;
	float shade = (0.62 - 0.36 * head) * (1.0 - rim * 0.61);
	color *= 1.0 - shade * draw;
	color += throat * beam * (0.13 + jaw * (0.45 + rim * 1.21) + face * 0.27);
	color += pearl_color * (0.26 * draw * rim + pulse * (0.21 + 0.78 * rim + face * 0.46));
	color += vec3(1.0, 0.81, 0.39) * strike_light.y * (face * (0.27 + rim * 1.06) + pow(gleam, 9.0));
	if (part == 4.0) { color += (jade ? gilt : opal) * action.y * 0.36; }
	if (reveal < 1.0) {
		float noise = stone_noise(world.xy * 11.0);
		float edge = reveal * 18.16 - front + noise * 0.61 - 2.26;
		float etched = 0.07 + 0.86 * rim + 0.21 * window + 0.12 * noise;
		if (part == 10.0) { etched += 0.42 * smoothstep(0.83, 1.0, UV.x); }
		vec3 spectral = mix(shadow, pearl_color, etched * 0.81);
		spectral += pearl_color * 0.26 * exp(-abs(world.y + 0.16 * sin(phase * 3.0 + front * 2.48)) * 1.8);
		color = mix(spectral, color, smoothstep(-0.68, 0.46, edge));
		color += pearl_color * 1.04 * exp(-2.64 * abs(edge));
	}
	// The auxiliary camera sees layer one only. Resolve Z at the surface
	// of the scales and claws, including the gap between the two jaws.
	if (CAMERA_VISIBLE_LAYERS == 1u) {
		float depth = world.z + 1.18 * (1.0 - smoothstep(1.9, 4.6, along));
		color = vec3(smoothstep(-0.072, 0.072, depth));
	}
	ALBEDO = color;
}
