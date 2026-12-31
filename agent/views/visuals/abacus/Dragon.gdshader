shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

uniform sampler2D spine : filter_linear, repeat_disable;
uniform bool jade;
uniform float phase;
// Draw, roar, recoil and signed distance into the close pass.
uniform vec4 action;
uniform float perspective;
uniform float pounce;
uniform vec3 grazing; // focus station, near surface depth, weight
uniform vec3 grip;
uniform vec3 rake;
uniform mat4 palm;
uniform vec3 crook;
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
varying flat float foreleg;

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
	reach = max(reach, pounce * (hind ? 0.27 : 1.0 + 0.15 * flank));
	float tuck = !hind && flank > 0.0 ? rake.x : 0.0;
	reach = mix(reach, -0.52, tuck);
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
	p = mix(p, vec3(0.0, socket) + (p - vec3(0.0, socket)) * 0.67, tuck);
	float thrust = max(max(action.y, pounce), 0.61 * action.w) * (1.0 - tuck);
	if (!hind && thrust > 0.0) {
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
		float angle = length(axis) * torque * 0.84 * thrust * (1.0 - 0.86 * action.z);
		axis /= max(length(axis), 0.00001);
		float extension = mix(0.29 + 0.11 * flank, -0.34, smoothstep(1.47, 1.95, bend));
		p = pivot + swing(p - pivot, axis, angle) * (1.0 + extension * thrust * (1.0 - action.z));
		n = swing(n, axis, angle);
	}
}

// Map a limb between two joints, keeping its thickness independent
// of its new length. The rings shared by two bones blend at the hinge.
vec3 bone(vec3 p, vec3 root, vec3 end, vec3 a, vec3 b, vec2 radii, mat3 frame, inout vec3 n) {
	vec3 direction = end - root;
	float u = dot(p - root, direction) / dot(direction, direction);
	vec3 offset = frame * (p - mix(root, end, u));
	vec3 axis = normalize(frame * direction);
	vec3 target = normalize(b - a);
	vec3 normal = cross(axis, target);
	float angle = atan(length(normal), dot(axis, target));
	normal /= max(0.00001, length(normal));
	n = swing(frame * n, normal, angle);
	return mix(a, b, u) + swing(offset, normal, angle) * mix(radii.x, radii.y, clamp(u, 0.0, 1.0));
}

// The splayed hand is pinned to the same wrist that terminates the
// forearm. Separate the finger fan from the flexion of the whole palm.
vec3 lunge(vec3 p, inout vec3 n, vec4 base, mat3 frame, float section, vec2 weights) {
	vec3 pivot = vec3(0.0, -0.038, -0.208);
	vec3 elbow = vec3(-0.31, -0.408, -0.398);
	vec3 hand = vec3(0.30, -0.864, -0.548);
	if (section < -2.25) {
		p -= hand;
		float id = round(weights.y * 255.0);
		if (id > 0.5) {
			mat2 fan = hinge((id - 2.5) * (0.142 - 0.309 * rake.y));
			mat2 curl = hinge(0.356 * rake.y - 0.078);
			p.xy = fan * p.xy;
			n.xy = fan * n.xy;
			p.yz = curl * p.yz;
			n.yz = curl * n.yz;
		}
		n = normalize(transpose(inverse(mat3(palm))) * n);
		return (palm * vec4(p, 1.0)).xyz;
	}
	vec3 root = base.xyz + frame * pivot * base.a;
	float size = length(palm[0].xyz);
	float bend = mix(base.a, size, 0.329);
	vec3 n2 = n;
	vec3 upper = bone(p, pivot, elbow, root, crook, vec2(base.a, bend), frame, n);
	vec3 lower = bone(p, elbow, hand, crook, palm[3].xyz, vec2(bend, size), frame, n2);
	n = normalize(mix(n, n2, weights.x));
	return mix(upper, lower, weights.x);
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
	vec3 rest = p;
	vec3 surface = NORMAL;
	if (UV2.y < -2.5) {
		// A narrow blink follows the slant of the socket, pupil and catchlight.
		float beat = phase * 1.19 + sin(phase * 0.64) * 0.26;
		float blink = 0.91 * pow(max(0.0, cos(beat - 2.2)), 445.0) + breath * 0.064;
		blink *= 1.0 - 0.97 * max(max(action.y, pounce), action.w);
		p.y -= blink * (p.y - 0.077 + 0.237 * (p.x - 0.272) - 0.22 * (abs(p.z) - 0.383));
		NORMAL.y /= 1.0 - blink;
	} else if (UV2.y < -1.5) {
		grasp(p, NORMAL, along, COLOR.gb, frame);
	} else if (UV2.y < -0.5) {
		float angle = -0.069 - 0.062 * sin(2.3 * phase) - 0.178 * breath;
		float open = max(max(action.y, 0.74 * pounce), action.w * (jade ? 0.31 : 0.46));
		mat2 jaw = hinge(mix(angle, -0.65 - 0.04 * cos(phase * 17.0), open));
		p.xy = jaw * (p.xy + vec2(0.12, 0.08)) - vec2(0.12, 0.08);
		NORMAL.xy = jaw * NORMAL.xy;
	} else {
		float t = phase * 2.72 + VERTEX.x * 2.22 + VERTEX.z * 1.87;
		float wind = 0.61 * pounce + 0.39 * action.y + 0.54 * action.z + 0.22 * abs(action.w);
		float gust = sin(phase * 10.62 + VERTEX.x * 3.86 - VERTEX.z * 1.36);
		vec2 flutter = vec2(0.23 * sin(t), 0.137 * cos(t + 0.85));
		// A strand straddling z = 0 must still taper to a single point.
		vec2 spread = 2.0 * smoothstep(vec2(-0.28), vec2(0.28), p.yz) - 1.0;
		flutter += wind * (vec2(0.42 * gust, 0.0) + vec2(0.19, 0.38) * spread);
		p.yz += flutter * UV2.y;
		p.x -= wind * 0.47 * UV2.y;
		// Fan the flattened cheek blades out to either side on the charge.
		// Keep the roots and the nose ornaments anchored to the skull.
		if (along < 0.01) {
			float side = sign(VERTEX.z);
			float splay = smoothstep(0.25, 0.55, abs(VERTEX.z)) * pounce * (1.0 - smoothstep(-0.39, 0.04, VERTEX.x));
			float crest = smoothstep(0.29, 0.97, VERTEX.y);
			p.z += side * splay * (0.33 * crest + 0.202 * smoothstep(0.28, 0.88, abs(VERTEX.x)));
			p.z += side * UV2.y * pounce * (1.23 - 0.35 * crest);
			// Peel the two moustaches clear of the eye sockets.
			float whisker = smoothstep(0.27, 0.462, VERTEX.x) * smoothstep(0.26, 0.48, abs(VERTEX.z));
			p.y -= 0.23 * pounce * whisker * smoothstep(0.0, 0.009, UV2.y);
		}
	}
	// Preserve the projected spine. The nearby muzzle, brows and claws
	// use their actual distance in front of the joint for foreshortening.
	vec3 offset = frame * p * center.a;
	offset.xy /= max(0.58, 1.0 - perspective * offset.z);
	world = center.xyz + offset;
	NORMAL = frame * NORMAL;
	foreleg = float(UV2.y < -1.5 && UV2.y > -2.5 && along < 2.84);
	if (rake.x > 0.0 && foreleg > 0.5) {
		vec3 reach = lunge(rest, surface, center, frame, UV2.y, COLOR.gb);
		world = mix(world, reach, rake.x);
		NORMAL = normalize(mix(NORMAL, surface, rake.x));
	}
	VERTEX = world;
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

// The optical axes point diagonally forward. Reconstruct the tangent
// plane on each globe so both cat's eyes remain visible head-on.
vec3 iris(vec3 point, vec3 reflected) {
	vec3 delta = vec3(point.xy, abs(point.z)) - vec3(0.316, 0.092, 0.401);
	vec2 uv = hinge(0.32) * vec2(0.68222 * delta.x - 0.73115 * delta.z, delta.y);
	uv /= vec2(0.151, 0.104);
	uv.x -= mix(-0.117 + 0.042 * sin(phase * 2.12), 0.542, max(pounce, 0.64 * action.w));
	float r = length(uv);
	float angle = atan(uv.y, uv.x + 0.0001);
	// The striations are bound to the iris. Fade their higher harmonics
	// as the eye shrinks to a few pixels on the far side of the dial.
	float pixel = length(fwidth(uv));
	float detail = 1.0 - smoothstep(0.056, 0.175, pixel);
	float knot = 2.9 * sin(13.0 * angle + 4.0 * r) + 0.8 * cos(27.0 * angle - 7.0 * r);
	float fiber = 0.5 + 0.5 * cos(47.0 * angle + knot);
	float spoke = mix(0.41, fiber * fiber, detail);
	float grain = 0.5 + 0.5 * cos(angle * 111.0 + knot * 3.1 + 4.3 * r);
	spoke += 0.46 * detail * detail * grain * grain * grain;
	float heat = 0.24 * action.y + 0.22 * pounce + 0.15 * breath;
	float inner = 1.0 - smoothstep(0.27, 0.929, r);
	float edge = exp(-28.0 * abs(r - 0.809));
	float shade = 1.0 - smoothstep(0.16, 0.73, uv.y + 0.08 * uv.x);
	vec3 spark = jade ? vec3(1.0, 0.445, 0.023) : vec3(0.007, 0.621, 0.928);
	vec3 white = jade ? vec3(1.0, 0.958, 0.52) : vec3(0.53, 1.0, 0.957);
	vec3 color = spark * (0.29 + 0.24 * inner + 0.505 * spoke + heat * 0.285);
	color += white * (inner * (0.35 + heat * 0.26) + 0.29 * edge + 0.177 * spoke);
	color *= (0.46 + 0.54 * shade) * (1.0 - 0.9 * smoothstep(0.68, 1.137, r));
	float slit = abs(uv.x + 0.17 * uv.y) + uv.y * uv.y * 0.245;
	float antialias = clamp(fwidth(slit), 0.013, 0.276);
	float pupil = smoothstep(-0.031 - antialias, 0.02 + antialias, 0.193 - 0.031 * pounce - slit);
	vec3 ink = vec3(0.003, 0.009, 0.016) + spark * (0.037 + 0.067 * (1.0 - shade));
	color = mix(color + white * 0.6 * exp(-33.0 * abs(slit - 0.239)), ink, pupil);
	vec2 spec = uv - vec2(-0.105, 0.142);
	float glint = exp(-119.0 * dot(spec, spec));
	spec += vec2(0.151, 0.106);
	glint += 0.89 * exp(-410.0 * dot(spec, spec));
	float pool = exp(-32.0 * abs(r - 0.593)) * smoothstep(0.11, 0.64, -uv.y);
	color += white * (pool * 0.47 + 0.186 * sparkle(reflected, vec3(0.51, 0.57, 0.4), 17.0));
	return color + vec3(1.0, 1.0, 0.953) * (1.62 * glint + 0.78 * sparkle(reflected, vec3(-0.32, 0.61, 0.51), 29.0));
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
	} else if (part == 14.0) {
		float grain = 12.0 * UV.x + 0.23 * cos(3.0 * TAU * UV.y + 5.0 * UV.x);
		float soft = 1.0 - smoothstep(0.13, 0.51, fwidth(grain));
		float line = (1.0 - smoothstep(0.011, 0.091, abs(fract(grain) - 0.452))) * soft;
		float ridge = pow(0.5 + 0.5 * cos(TAU * (grain - 0.548)), 12.0) * soft;
		float cuff = smoothstep(0.121, 0.127, UV.x) * (1.0 - smoothstep(0.163, 0.172, UV.x));
		color = alloy * (0.79 + 0.21 * sun - 0.21 * line) + gilt * (0.11 * ridge + 0.38 * rim);
		color = mix(color, shadow * 0.61 + 0.24 * glaze + 0.25 * window, cuff * 0.74);
		color += gilt * 0.524 * exp(-181.0 * abs(abs(UV.x - 0.146) - 0.024));
	} else if (part == 17.0) {
		// A dark channel in each blade catches a narrow line of reflected
		// enamel from the next. Preserve the gilded cutting edge.
		float side = 0.5 + 0.5 * cos(2.0 * TAU * UV.y);
		float inner = (1.0 - smoothstep(0.09, 0.81, side)) * sin(PI * UV.x);
		float keel = pow(max(0.0, 1.0 - side), 9.0);
		float rake_line = exp(-abs(side - 0.292 - 0.145 * sin(UV.x * PI)) * 37.0);
		float line = pow(0.5 + 0.5 * cos(118.0 * UV.y - UV.x * 3.17), 7.0);
		vec3 inlay = mix(shadow, glaze, 0.19 + 0.303 * sun) + 0.09 * line * gilt;
		color = mix(alloy, inlay, 0.93 * inner);
		color += (0.51 * rake_line + 0.37 * keel) * smoothstep(0.18, 0.59, UV.x) * gilt;
		color += rim * gilt * 0.43 + 0.17 * fill;
		color *= smoothstep(0.04, 0.48, UV.x) * 0.89 + 0.26;
	} else if (part == 15.0) {
		// Polished keratin has a darker root, narrow striations, a hot
		// convex edge and a translucent point lit by the grazing glass.
		float tip = smoothstep(0.22, 1.0, UV.x);
		float edge = pow(0.5 + 0.5 * cos(TAU * UV.y * 2.0), 13.0);
		float grain = stone_noise(vec2(5.0 * UV.x, 186.0 * UV.y));
		float seam = smoothstep(0.0, 0.36, UV.x + 0.034 * grain);
		vec3 ivory = mix(vec3(0.63, 0.35, 0.16), vec3(1.0, 0.98, 0.86), 0.23 + 0.77 * sun);
		ivory = mix(ivory, vec3(0.82, 0.99, 1.0), float(jade) * (0.16 + 0.37 * sun));
		color = mix(alloy * 0.67, ivory, seam) * (0.57 + 0.27 * sun + 0.22 * grain + 0.18 * tip);
		color += pearl_color * (0.42 * edge + 0.4 * rim + 0.62 * window + 0.38 * fill);
		float split = pow(0.5 + 0.5 * sin(UV.y * TAU * 3.0 + UV.x * 1.33), 21.0);
		color *= 0.74 + 0.22 * seam - 0.18 * split;
		color += vec3(0.97, 0.92, 0.78) * split * (0.17 + 0.56 * sun);
		color += (jade ? vec3(0.19, 0.78, 1.0) : vec3(1.0, 0.59, 0.19)) * rake.z * tip * tip * 0.67;
	} else if (part == 16.0) {
		float groove = abs(fract(UV.y * 11.0 + UV.x * 0.57) - 0.5);
		float crest = pow(0.5 + 0.5 * cos(UV.y * 11.0 * TAU + UV.x * 3.58), 5.0);
		color = mix(hide, alloy, 0.29 + 0.29 * crest) * (0.67 + 0.33 * sun);
		color += gilt * (0.32 * rim + 0.29 * exp(-groove * 32.0)) + 0.45 * window;
	} else if (part == 2.0) {
		color = mix(vec3(0.38, 0.17, 0.062), vec3(1.0, 0.97, 0.812), 0.28 + 0.72 * sun);
		color *= 0.66 + 0.48 * smoothstep(0.02, 0.74, UV.x);
	} else if (part == 3.0) {
		color = vec3(0.018, 0.005, 0.015) + window * 0.27;
	} else if (part == 5.0) {
		float comb = 0.5 + 0.5 * sin(UV.y * 72.0 + 3.0 * UV.x);
		vec3 silk = jade ? vec3(0.76, 0.98, 0.89) : vec3(1.0, 0.562, 0.122);
		color = mix(hide, silk, 0.58 * UV.x + 0.21 * sun) * (0.76 + 0.38 * comb);
		color += pearl_color * (0.23 * rim + 0.18 * band);
	} else if (part == 6.0) {
		color = vec3(0.34, 0.018, 0.031) * (0.35 + sun) * (0.31 + 0.69 * UV.x);
		color += vec3(0.85, 0.41, 0.21) * (0.21 * window + 0.18 * rim);
	} else if (part == 7.0) {
		float belly = smoothstep(0.314, 0.40, 0.5 - abs(UV.y - 0.5));
		float rib = fract(UV.x * 5.21 + 4.3 * abs(UV.y - 0.5));
		float groove = smoothstep(0.0, 0.23, rib) * (1.0 - 0.71 * smoothstep(0.79, 1.0, rib));
		color = mix(0.36 * hide, alloy * (0.28 + 0.68 * groove), belly);
		color *= smoothstep(0.0, 0.89, distance_from_head) * 0.69 + 0.31;
	} else if (part == 8.0) {
		float depth = clamp(n.z, 0.0, 1.0);
		float star = sparkle(r, vec3(-0.27, 0.61, 0.75), 33.0);
		float cut = pow(0.5 + 0.5 * cos(8.0 * atan(n.y, n.x + 0.001) + 6.0 * depth), 3.0);
		vec3 gem = mix(vec3(0.158, 0.002, 0.006), vec3(1.0, 0.147, 0.018), (0.31 + 0.54 * cut) * (0.41 + sun));
		color = gem + rim * gilt * 0.48 + window + 1.39 * star;
		color += vec3(1.0, 0.21, 0.041) * depth * depth * (0.18 + 0.71 * pounce);
	} else if (part == 9.0) {
		vec3 relief = scales(UV * vec2(1.47, 0.67));
		float strip = pow(0.5 + 0.5 * cos(19.0 * UV.x + relief.z * 5.3), 6.0);
		vec3 base = hide * (0.56 + 0.51 * relief.y) + pearl_color * strip * (0.06 + 0.17 * rim);
		color = mix(base, alloy, (0.39 * sun + 0.22) * relief.x);
		color += pearl_color * (0.14 * rim + 0.16 * fill) + 0.09 * stone_noise(UV * vec2(173.0, 39.0)) * glaze;
	} else if (part == 10.0) {
		// Hand-engraved scutes. The nested edges follow the actual curved
		// overhang. Filter the grooves as the plates move away from us.
		float grain = stone_noise(vec2(UV.x * 14.0 + front * 21.0, UV.y * 7.3));
		float age = stone_noise(vec2(front * 6.93, bind_pose.z * 18.3 + 14.2 * bind_pose.y));
		float edge = smoothstep(0.876, 0.955, UV.x);
		float glint = sparkle(r, vec3(0.49, 0.75, 0.46), 29.0);
		float width = fwidth(UV.x) + 0.31 * fwidth(UV.y);
		float detail = 1.0 - smoothstep(0.041, 0.126, width);
		float layer = smoothstep(0.193, 0.73, UV.x);
		float patina = (0.79 + 0.119 * age + 0.154 * grain) * (1.0 - 0.39 * UV.y * UV.y);
		color = hide * patina * (0.352 + layer * 0.74) + pearl_color * glint * 0.7;
		color = mix(color, alloy, edge * (0.58 + 0.35 * sun));
		float shine = 0.5 + 0.5 * sin(front * 2.57 - 12.7 * phase + 3.1 * r.y);
		float hot = pow(shine, 11.0);
		float facing = clamp(0.5 + dot(n, normalize(vec3(-0.31, 0.61, 0.5))), 0.0, 1.0);
		vec3 fire = mix(glaze, pearl_color, 0.57 + 0.23 * hot);
		float wall = 1.0 - smoothstep(0.84, 1.0, abs(UV.y));
		float etch = UV.x + 0.108 * UV.y * UV.y;
		float line = exp(-abs(etch - 0.784) * 65.0);
		float carve = exp(-abs(etch - 0.733) * 76.0);
		float lip = exp(-abs(UV.x - 0.908) * 81.0);
		color *= 1.0 - detail * (0.61 * carve + 0.19 * line);
		color += fire * line * wall * (0.168 + 0.39 * facing + 0.74 * hot) * detail;
		color += gilt * lip * (0.17 + 0.59 * facing + 0.66 * hot);
		float feather = abs(UV.y) + 0.397 * (UV.x - 0.63) + 0.012 * grain;
		float stria = pow(0.5 + 0.5 * cos(36.0 * feather), 4.0);
		float seed = length(vec2((UV.x - 0.55) * 2.1, UV.y));
		float heart = exp(-abs(seed - 0.191) * 35.0) * (1.0 - smoothstep(0.481, 0.625, UV.x));
		color += detail * fire * (0.096 * stria * layer * (1.0 - edge) + 0.29 * heart) * (0.39 + facing);
		color += fire * (0.10 + 0.39 * sun) * hot * layer;
		if (grazing.z > 0.0) {
			// A reflected band of the opposite dragon crosses the relief.
			// Thin incisions break up the band along the rim of each scale.
			float land = along - grazing.x + 0.39 * n.y - 0.12 * r.x;
			float sweep = exp(-abs(land) * 2.43) * grazing.z;
			float glancing = pow(max(0.0, 0.55 + 0.45 * r.y), 4.0);
			float strake = exp(-abs(etch - 0.612 + 0.042 * sin(5.0 * UV.y)) * 134.0);
			float rimlet = exp(-abs(etch - 0.844 + 0.014 * age) * 175.0);
			vec3 reflected = jade ? vec3(1.0, 0.61, 0.156) : vec3(0.17, 0.91, 1.0);
			color *= 1.0 - grazing.z * (0.131 * (1.0 - facing) + 0.34 * strake * detail);
			color += mix(pearl_color, reflected, 0.68) * sweep * (0.083 + 0.54 * glancing + 0.48 * lip);
			color += mix(gilt, reflected, 0.42 * hot) * detail * (0.31 + 1.06 * sweep) * rimlet;
		}
		color *= 0.34 + 0.66 * smoothstep(0.12, 0.94, distance_from_head);
	} else if (part == 11.0) {
		vec3 inlay = jade ? vec3(0.004, 0.16, 0.174) : vec3(0.223, 0.031, 0.008);
		float fillet = pow(0.5 + 0.5 * sin(UV.y * TAU * 6.0 + UV.x * 4.2), 8.0);
		color = inlay * (0.39 + 1.37 * sun) + alloy * (0.19 * fillet + 0.33 * rim) + 0.47 * window;
	} else if (part == 12.0) {
		color = vec3(0.031, 0.005, 0.004) + 0.12 * rim * glaze;
	} else if (part == 13.0) {
		color = vec3(0.063, 0.002, 0.006) * (0.48 + 0.53 * sun) + 0.12 * rim * glaze;
	}
	if (foreleg > 0.5 && rake.x > 0.0) {
		float shine = sparkle(r, vec3(0.38, -0.69, 0.93), 17.0);
		float facing = smoothstep(-0.12, 0.89, n.z);
		float lead = max(0.0, dot(n, normalize(vec3(jade ? -0.81 : 0.81, 0.45, 0.24))));
		vec3 trim = jade ? vec3(0.098, 0.91, 1.0) : vec3(1.0, 0.561, 0.118);
		float strike = (0.31 + 0.69 * rake.z) * pow(max(0.0, -n.y), 3.0) * facing;
		float rim_light = part == 15.0 ? 0.43 : 0.92;
		color += rake.x * rim_light * (pearl_color * (0.614 * shine + 0.31 * rim + 0.096 * lead)
				+ trim * (0.12 * lead * lead + 0.58 * strike));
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
	if (part == 4.0) { color = iris(bind_pose, r); }
	if (part == 12.0) { color = 0.34 * color + vec3(0.087, 0.026, 0.005) * (0.59 + 1.76 * rim); }
	if (part == 13.0) { color = color * 0.73 + vec3(0.27, 0.045, 0.035) * (0.42 + 0.52 * sun) + throat * (0.11 + 0.13 * pounce) * beam; }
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
		float sharp = (1.0 - smoothstep(1.1, 6.4, along)) * smoothstep(-1.3, 1.26, depth);
		sharp = max(sharp, smoothstep(3.2, 6.1, depth));
		// The green channel isolates each finger held against the lens
		// and, later, the narrow strip of back crossing the focus plane.
		float offset = length(vec2(0.64 * (along - grazing.x), world.z - grazing.y));
		float in_focus = 1.0 - smoothstep(0.39, 2.48, offset);
		float hold = grazing.z > 0.0 ? in_focus : foreleg * rake.x;
		// The sign still splits the near arc at red = 0.5. Preserve
		// surface depth for the flying glass on both sides of this plane.
		color = vec3(clamp(0.5 + depth * 0.057, 0.0, 1.0), hold, sharp);
	}
	ALBEDO = color;
}
