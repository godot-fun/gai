shader_type spatial;
render_mode unshaded;

uniform vec3 pigment : source_color;
uniform int pattern = 0;
uniform vec3 screen_light = vec3(0.0);
uniform float concentration;
uniform float whisker_flex;
uniform vec3 body_shadow;
uniform vec2 mouse_center;
uniform float pupil = 0.51;
uniform vec2 look;
uniform float lid_drop;
uniform float lid_curve = 1.0;
uniform float smirk;
uniform float smile_bend = 1.0;
uniform float lower_lid;
uniform float star_eye;
uniform vec2 bell_center = vec2(0.0, 0.45);
uniform vec3 elbow_left;
uniform vec3 elbow_right;
uniform vec3 pad_left;
uniform vec3 pad_right;
uniform float blush = 0.0;
uniform vec4 paw_contacts;
uniform vec4 key_waves;
uniform float sweep_x = -2.0;
uniform vec2 reflection;
varying vec3 stage_pos;
varying vec3 local;
varying vec3 face_key;

#include "Tail.gdshaderinc"

#include "Paw.gdshaderinc"

#include "Cheeks.gdshaderinc"

#include "Arm.gdshaderinc"

void vertex() {
	if (wrist.y < 0.0) {
		bend_arm(VERTEX, NORMAL);
	}
	if (squash != 0.0) {
		shape_chest(VERTEX);
	}
	if (cheek_fur) {
		shape_cheeks(VERTEX);
		face_key = vec3(-0.48, 0.78, 0.53) * mat3(MODELVIEW_MATRIX);
	}
	if (soft_pad) {
		compress_pad(VERTEX, MODEL_MATRIX);
	}
	if (pattern == 9) {
		VERTEX.x *= 0.93 + 0.54 * VERTEX.y;
	}
	float compact = 1.0 - smoothstep(400.0, 800.0, VIEWPORT_SIZE.y);
	if (pattern == 14 || pattern == 15) {
		float tip = 0.5 + (pattern == 14 ? -0.5 : 0.5) * VERTEX.x;
		VERTEX.y *= (1.25 - 0.78 * tip) * (1.0 + 0.26 * compact);
		VERTEX.y += tip * tip * (whisker_flex - 1.82);
	}
	local = VERTEX;
	if (pattern == 11) {
		VERTEX.xy += NORMAL.xy * (0.005 * compact);
		VERTEX.y += smirk * local.x * abs(local.x);
		VERTEX.y += (smile_bend - 1.0) * (VERTEX.y - NORMAL.y * 0.016);
	}
	if (pattern == 7) {
		VERTEX.xy *= 1.0 + 0.058 * compact;
		float height = max(0.016, length(MODEL_MATRIX[1].xyz));
		VERTEX.y += (1.0 - smoothstep(0.026, 0.10, height)) * lid_curve * (0.031 - 0.058 * local.x * local.x) / height;
	}
	stage_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (pattern == 3) {
		local.y = curve_tail(VERTEX, NORMAL);
	}
}

// The markings stay attached to the rounded head as it tilts.
float fur_mark(vec2 p, float slope) {
	p.y += p.x * slope;
	return 1.0 - smoothstep(0.42, 1.0, length(p * vec2(14.0, 58.0)));
}

void fragment() {
	vec3 c = pigment;
	if (pattern == 1) {
		vec2 p = vec2(abs(local.x), local.y);
		float bib = length(vec2(p.x, (p.y + 0.96) * 1.12));
		// Short tufts along the cream cheek boundary.
		bib += smoothstep(0.32, 0.58, p.x) * 0.034 * sin(46.0 * p.x + 12.0 * p.y);
		c = mix(c, vec3(1.0, 0.65, 0.19), 0.36 * smoothstep(0.22, 0.87, p.y));
		c = mix(vec3(1.0, 0.91, 0.74), c, smoothstep(0.89, 0.91, bib));
		float muzzle = length((p - vec2(0.081, -0.205)) * vec2(6.9, 8.8));
		c = mix(c, vec3(1.0, 0.97, 0.84), 0.64 * (1.0 - smoothstep(0.46, 1.0, muzzle)));
		float nose = length((p - vec2(0.0, -0.119)) * vec2(10.8, 23.0));
		c *= 0.83 + 0.17 * smoothstep(0.04, 1.0, nose);
		float arc = abs(p.y - 0.716 + p.x * p.x * 0.49);
		float lock = (1.0 - smoothstep(0.008, 0.041, arc)) * smoothstep(0.41, 0.47, p.x)
			* (1.0 - smoothstep(0.59, 0.69, p.x)) * smoothstep(0.36, 0.65, local.z);
		c = mix(c, vec3(1.0, 0.78, 0.36), lock * 0.58);
		float cheek_dist = length((p - vec2(0.57, -0.19)) * vec2(5.2, 8.8));
		c = mix(c, vec3(1.0, 0.27, 0.35), blush * 0.78 * (1.0 - smoothstep(0.22, 1.0, cheek_dist)));
		float streak = min(length(vec2(p.x * 12.0, (p.y - 0.95) * 1.83)),
			length(vec2((p.x - 0.21 - p.y * 0.12 + 0.022 * sin(p.y * 6.1)) * 13.0, (p.y - 0.96) * 2.2)));
		float cheek = length(vec2((p.x - 1.0) * 4.7, (abs(p.y + 0.02) - 0.14) * 17.0));
		c = mix(vec3(0.68, 0.135, 0.042), c, smoothstep(0.91, 1.04, min(streak, cheek)));
	}
	if (pattern == 2) {
		c = mix(c, vec3(1.0, 0.91, 0.74), smoothstep(0.48, 0.51, local.z - local.y * 0.38
			+ 0.049 * sin(26.0 * local.x + local.y * 9.0) * smoothstep(0.03, 0.37, local.y)));
		// Layered cream ruff. The two outer tips sit higher than the centre.
		float x = abs(local.x);
		float cut = min(0.84 * x - 0.14, 0.99 * abs(x - 0.215) - 0.055);
		float seam = local.y - cut;
		float front = smoothstep(0.68, 0.88, local.z) * (1.0 - smoothstep(0.32, 0.49, x));
		c *= mix(vec3(1.0), vec3(0.97, 0.76, 0.63), front * smoothstep(-0.11, 0.0, seam));
		c = mix(c, vec3(1.0, 0.956, 0.812), front * smoothstep(-0.009, 0.013, seam));
	}
	if (pattern == 3) {
		float split = abs(local.x);
		float fringe = 0.023 * smoothstep(0.12, 0.42, split) - 0.016 * smoothstep(0.46, 0.61, split);
		if (local.y > 0.724 + fringe) {
			c = vec3(1.0, 0.91, 0.74);
		} else if (fract(local.y * 4.0) > 0.63) {
			c = vec3(0.68, 0.135, 0.042);
		}
	}
	// Sparse, model-space strokes fade away on compact stages.
	if (pattern == 1 || pattern == 2) {
		vec2 p = vec2(abs(local.x), local.y);
		vec2 origin = pattern == 1 ? vec2(0.69, 0.28) : vec2(0.51, 0.14);
		vec2 d = p - origin;
		float fur = fur_mark(d, 0.39) + fur_mark(d - vec2(0.028, -0.042), 0.52);
		c = mix(c, vec3(1.0, 0.85, 0.58), 0.37 * fur * smoothstep(410.0, 860.0, VIEWPORT_SIZE.y));
	}
	float light = dot(normalize(NORMAL), normalize(vec3(-0.48, 0.78, 0.53)));
	float detail = smoothstep(440.0, 860.0, VIEWPORT_SIZE.y);
	if (pattern == 1 || pattern == 2) {
		// A few stationary brush strokes break up the terminator on the fur.
		light += detail * 0.021 * sin(26.0 * local.x + 7.0 * local.y) * sin(18.0 * local.y);
	}
	if (pattern == 1) {
		// Keep the terminator off the muzzle while the head rolls and turns.
		vec3 key = face_key;
		float boundary = dot(local.xy, normalize(key.xy)) + 0.42 + 0.43 * key.z;
		boundary += 0.11 * (1.0 - smoothstep(0.12, 0.48, length(local.xy + vec2(0.0, 0.22))));
		light = mix(light, boundary, 0.73 * smoothstep(0.16, 0.65, local.z));
	}
	float shade = smoothstep(-0.11, -0.026, light);
	vec3 tint = mix(vec3(0.87, 0.61, 0.63), vec3(1.0), shade);
	if (pattern == 2) {
		// Collar and chin occlusion on the chest.
		c *= mix(vec3(1.0), vec3(0.79, 0.60, 0.55), smoothstep(0.23, 0.53, local.y));
		float bell = length((local.xy - bell_center) * vec2(3.9, 4.2));
		c *= 0.68 + 0.32 * smoothstep(0.32, 1.0, bell);
	}
	if (pattern == 4) {
		// Palm pads rotate into view when the forepaws turn outward.
		vec2 palm = vec2(abs(local.x), local.z);
		float pad = length((palm - vec2(0.0, -0.23)) * vec2(0.84, 1.0)) - 0.28;
		pad = min(pad, length(palm - vec2(0.18, 0.27)) - 0.14);
		pad = min(pad, length(palm - vec2(0.49, 0.12)) - 0.13);
		float reveal = smoothstep(0.0, 0.35, -normalize(MODEL_MATRIX[1].xyz).y);
		c = mix(c, vec3(1.0, 0.43, 0.41), reveal * (1.0 - smoothstep(-0.025, 0.015, pad)) * smoothstep(0.35, 0.58, -local.y));
		float pad_edge = smoothstep(-0.14, -0.02, pad) * (1.0 - smoothstep(-0.02, 0.04, pad));
		c *= 1.0 - 0.18 * pad_edge * reveal * smoothstep(0.35, 0.58, -local.y);
		float crease = abs(abs(local.x) - 0.30 + 0.09 * local.y);
		float toes = (1.0 - smoothstep(0.012, 0.085, crease)) * smoothstep(0.74, 0.92, -local.y);
		c = mix(c, vec3(0.53, 0.27, 0.17), toes * 0.54 * (1.0 - reveal));
	}
	if (pattern == 5) {
		float wood = local.y + 0.035 * sin(local.x * 5.0 + local.y);
		float grain = sin(wood * 19.0 + sin(local.x * 7.0) + 0.65 * sin(local.x * 15.0));
		c *= 0.94 + 0.023 * grain * detail + 0.18 * smoothstep(0.72, 0.93, local.y);
		c *= 0.84 + 0.16 * smoothstep(-0.96, -0.76, local.y);
		float lip = 1.0 - smoothstep(0.025, 0.13, abs(local.y - 0.81));
		c *= 1.0 - 0.12 * local.x * local.x;
		c += vec3(0.16, 0.10, 0.055) * lip;
	}
	if (pattern == 5 && NORMAL.y > 0.5) {
		vec2 d = abs(stage_pos.xz - vec2(0.38, 1.24)) - vec2(1.0, 0.32);
		float airborne = smoothstep(0.0, 0.27, body_shadow.y);
		vec2 offset = stage_pos.xz - vec2(body_shadow.x + 0.12, 0.53);
		float shadow = length(offset * vec2(0.87, 1.61));
		float pads = min(length(stage_pos.xz - pad_left.xz) + pad_left.y * 0.23,
			length(stage_pos.xz - pad_right.xz) + pad_right.y * 0.23);
		c *= 1.0 - (0.33 - airborne * 0.23) * (1.0 - smoothstep(0.25, 1.1, shadow));
		c *= 0.8 + 0.2 * smoothstep(0.17, 0.59, pads);
		float mouse_dist = length((stage_pos.xz - mouse_center) * vec2(1.25, 0.86));
		c *= 0.49 + 0.51 * smoothstep(0.12, 0.34, mouse_dist);
		float keyboard = length(max(d, vec2(0.0)));
		float stand = length((stage_pos.xz - vec2(-1.49, 0.9)) * vec2(0.7, 1.0));
		c *= 0.62 + 0.38 * smoothstep(0.0, 0.21, min(keyboard, stand - 0.21));
	}
	if (pattern == 6) {
		float cap = smoothstep(0.06, 0.8, local.y);
		c *= mix(vec3(0.75, 0.66, 0.72), vec3(1.0), cap);
		c += vec3(0.15, 0.12, 0.08) * (1.0 - smoothstep(0.04, 0.21, abs(local.y - 0.61)));
		float bevel = smoothstep(0.73, 0.97, max(abs(local.x), abs(local.z)));
		c *= 0.82 + 0.18 * smoothstep(-0.8, 0.7, local.y) - bevel * 0.07;
		float press = smoothstep(0.002, 0.035, 0.49 - MODEL_MATRIX[3].y);
		c = mix(c, vec3(1.0, 0.65, 0.22), press * 0.55);
		vec2 dx = abs(vec2(stage_pos.x) - paw_contacts.xy);
		vec2 lift = smoothstep(vec2(0.56), vec2(1.04), paw_contacts.zw);
		vec2 contact = (1.0 - lift) * (1.0 - smoothstep(vec2(0.08), vec2(0.31) + lift * 0.19, dx));
		c *= 1.0 - 0.42 * max(contact.x, contact.y);
		vec2 distance_x = abs(vec2(MODEL_MATRIX[3].x) - key_waves.xy);
		vec2 wave = (1.0 - smoothstep(vec2(0.0), vec2(0.17), abs(distance_x - key_waves.zw * 2.2)))
			* (1.0 - smoothstep(vec2(0.04), vec2(0.25), key_waves.zw));
		float sweep = 1.0 - smoothstep(0.03, 0.32, abs(stage_pos.x - sweep_x));
		c = mix(c, vec3(1.0, 0.63, 0.16), max(wave.x, wave.y) * 0.34);
		c = mix(c, vec3(0.38, 1.0, 0.81), sweep * 0.83);
	}
	vec3 sheen = vec3(0.09, 0.055, 0.025) * smoothstep(0.94, 0.96, light);
	if ((pattern >= 1 && pattern <= 4) || pattern == 8) {
		vec3 n = normalize(NORMAL);
		float bounce = smoothstep(0.22, 0.92, -n.y);
		sheen += vec3(0.126, 0.062, 0.031) * bounce * (1.0 - smoothstep(1.0, 3.2, stage_pos.y));
		sheen += vec3(0.036, 0.043, 0.092) * smoothstep(0.16, 0.97, n.x) * (1.0 - shade);
		float bounce_band = 1.0 - smoothstep(-0.65, -0.26, light);
		tint *= mix(vec3(1.0), vec3(0.85, 0.78, 0.88), bounce_band);
		tint += vec3(0.052, 0.038, 0.025) * smoothstep(0.72, 0.78, light);
		tint *= mix(vec3(0.99, 0.89, 0.82), vec3(1.0), smoothstep(0.43, 0.48, light));
		float rim = (1.0 - smoothstep(0.10, 0.48, n.z)) * smoothstep(-0.22, 0.64, light);
		sheen += mix(vec3(0.37, 0.23, 0.09), vec3(0.26, 0.24, 0.20), c.b) * rim;
	}
	if (pattern == 1) {
		float mask = (1.0 - smoothstep(0.33, 0.78, length(local.xy * vec2(1.0, 1.45)))) * smoothstep(0.25, 0.7, local.z);
		tint = mix(tint, vec3(1.0, 0.96, 0.93), mask * 0.38);
		float edge_band = 1.0 - smoothstep(0.08, 0.31, NORMAL.z);
		sheen += vec3(0.21, 0.092, 0.036) * edge_band * (1.0 - shade);
		float root = length((vec2(abs(local.x), local.y) - vec2(0.64, 0.74)) * vec2(4.1, 6.4));
		c *= 0.84 + 0.16 * smoothstep(0.13, 1.0, root);
		float pad_distance = min(distance(stage_pos, pad_left), distance(stage_pos, pad_right));
		float occlusion = 1.0 - smoothstep(0.21, 0.42, pad_distance);
		c *= mix(vec3(1.0), vec3(0.85, 0.67, 0.61), occlusion);
		float chin = smoothstep(0.47, 0.92, -local.y);
		c *= mix(vec3(1.0), vec3(0.96, 0.81, 0.74), chin);
	}
	if (pattern == 2) {
		float touch = min(distance(stage_pos, pad_left), distance(stage_pos, pad_right));
		c *= 0.78 + 0.22 * smoothstep(0.24, 0.52, touch);
		float arm = min(distance(stage_pos, elbow_left), distance(stage_pos, elbow_right));
		c *= mix(vec3(0.74, 0.55, 0.49), vec3(1.0), smoothstep(0.17, 0.46, arm));
	}
	if (pattern == 1 || pattern == 2 || (pattern >= 4 && pattern <= 6) || pattern == 8) {
		vec3 to_panel = vec3(-1.49, 1.15, 1.35) - stage_pos;
		vec3 incoming = mat3(VIEW_MATRIX) * normalize(to_panel);
		float bounce = max(dot(normalize(NORMAL), incoming), 0.0);
		float falloff = 1.0 - smoothstep(1.3, 3.2, length(to_panel));
		float pool = bounce * falloff;
		if (pattern == 5 && NORMAL.y > 0.35) {
			float stripe = abs(stage_pos.x + 1.49 - 0.3 * (stage_pos.z - 0.9));
			pool += 0.58 * (1.0 - smoothstep(0.04, 0.73, stripe));
		}
		c *= 1.0 - 0.45 * length(screen_light) * pool;
		sheen += screen_light * pool * 1.4;
	}
	if (pattern == 7) {
		// Keep catchlights inside the moving upper lid.
		float lid = 1.03 - lid_drop - (0.29 + concentration * 0.074) * local.x * local.x;
		float bottom = -1.03 + lower_lid + 0.17 * local.x * local.x;
		if (local.y > lid || local.y < bottom) {
			discard;
		}
		vec2 uv = local.xy - look;
		float iris = smoothstep(pupil, pupil + 0.1, length(uv * vec2(1.0 + 0.27 * concentration, 1.0 - 0.12 * concentration))) * (1.0 - smoothstep(0.83, 0.94, length(local.xy)));
		float amber = smoothstep(-0.12, 0.83, -local.y);
		c = mix(vec3(0.029, 0.012, 0.028), mix(pigment, vec3(0.74, 0.28, 0.055), amber), iris);
		float honey = smoothstep(0.28, 0.75, -uv.y) * iris;
		c += vec3(0.24, 0.17, 0.035) * honey;
		c += vec3(0.043, 0.035, 0.085) * smoothstep(0.08, 0.57, local.y);
		float crescent = (1.0 - smoothstep(0.02, 0.105, abs(length(uv) - 0.74))) * iris * amber;
		sheen = vec3(0.55, 0.32, 0.08) * crescent + screen_light * iris * amber * 0.85;
		uv = local.xy - look * 0.32 - reflection;
		float compact = 1.0 - smoothstep(380.0, 850.0, VIEWPORT_SIZE.y);
		uv *= 1.0 - 0.075 * compact;
		float glint = 1.0 - smoothstep(0.21, 0.28, length((uv - vec2(-0.29, 0.32)) * vec2(1.0, 1.35)));
		vec2 pin = local.xy - look * 0.68 + reflection * 0.36;
		glint += 1.0 - smoothstep(0.075, 0.15, length((pin - vec2(0.34, -0.29)) * vec2(1.0, 1.35)));
		glint += detail * 0.68 * (1.0 - smoothstep(0.035, 0.091, length(pin - vec2(-0.48, -0.36))));
		c = mix(c, vec3(1.0, 0.96, 0.9), glint) * (1.0 - smoothstep(lid - 0.14, lid, local.y));
		sheen += screen_light * (1.0 - smoothstep(0.04, 0.16, abs(length(uv) - 0.73))) * smoothstep(0.1, 0.6, -uv.x);
		c *= 1.0 - 0.26 * smoothstep(lid - 0.38, lid, local.y);
		float liner = (1.0 - smoothstep(0.022, 0.112 + compact * 0.04, lid - local.y)) * (1.0 - smoothstep(0.68, 1.0, abs(local.x)));
		c = mix(c, vec3(0.045, 0.012, 0.022), liner);
		// Cool translucent reflection above the pupil and a fine wet lower edge.
		float dome = smoothstep(0.04, 0.14, uv.y - 0.26 * uv.x * uv.x);
		float film = 1.0 - smoothstep(0.014, 0.072, abs(length(local.xy) - 0.86));
		sheen += vec3(0.048, 0.052, 0.098) * dome * smoothstep(0.06, 0.64, NORMAL.z);
		sheen += vec3(0.47, 0.28, 0.17) * film * smoothstep(0.56, 0.84, -local.y) * detail;
		sheen *= 1.0 - liner;
		vec2 ray = abs(uv);
		float star = dot(sqrt(ray), vec2(1.0));
		c = mix(c, vec3(1.0, 0.89, 0.45), star_eye * (1.0 - smoothstep(0.65, 0.77, star)));
		tint = vec3(1.0);
	}
	if (pattern == 12) {
		float tip = smoothstep(-0.06, 0.47, local.y);
		float lip = length(vec2(local.x, max(0.0, local.y - 0.35))) + 0.49 * local.y - 0.246;
		float inner = (1.0 - smoothstep(-0.009, 0.01, lip)) * smoothstep(0.016, 0.065, local.z);
		vec3 rose = mix(vec3(0.64, 0.065, 0.084), vec3(1.0, 0.37, 0.28), tip);
		rose *= 1.0 - 0.25 * smoothstep(-0.053, 0.0, lip);
		c = mix(c, rose, inner);
		tint = mix(tint, vec3(1.0), inner * 0.87);
		sheen += vec3(0.23, 0.13, 0.044) * tip * smoothstep(0.0, 0.035, lip);
	}
	if (pattern == 13) {
		// The LED and inset lip are part of the bezel, with no extra meshes.
		float led = length((local.xy - vec2(0.72, -0.914)) * vec2(1.35, 1.0));
		float lip = max(abs(local.x) * 1.13, abs(local.y) * 1.2);
		c *= 0.78 + 0.22 * smoothstep(1.0, 1.08, lip);
		c = mix(c, vec3(0.055, 0.25, 0.28) + screen_light * 2.0, 1.0 - smoothstep(0.03, 0.052, led));
	}
	if (pattern == 10) {
		float band = NORMAL.y - 0.26 * NORMAL.x;
		c = mix(vec3(0.88, 0.27, 0.032), pigment, smoothstep(-0.32, -0.19, band));
		sheen += vec3(0.54, 0.33, 0.13) * (1.0 - smoothstep(0.04, 0.18, abs(band + 0.62)));
		c *= 0.74 + 0.26 * smoothstep(-0.19, -0.12, local.y);
		c *= 1.0 - 0.54 * (1.0 - smoothstep(0.02, 0.09, abs(local.y - 0.08)));
		sheen += vec3(0.29, 0.21, 0.08) * smoothstep(0.33, 0.44, local.y);
	}
	ALBEDO = c * tint + sheen;
}
