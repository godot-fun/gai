shader_type spatial;
render_mode unshaded;

uniform vec3 pigment : source_color;
uniform int pattern = 0;
uniform vec3 screen_light = vec3(0.0);
uniform float pupil = 0.51;
uniform vec2 look;
uniform float lid_drop;
uniform float blush = 0.0;
uniform vec4 paw_contacts;
varying vec3 stage_pos;
varying vec3 local;

#include "Tail.gdshaderinc"

void vertex() {
	local = VERTEX;
	stage_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (pattern == 3) {
		local.y = curve_tail(VERTEX, NORMAL);
	}
}

// The markings stay attached to the rounded head as it tilts.
void fragment() {
	vec3 c = pigment;
	if (pattern == 1) {
		vec2 p = vec2(abs(local.x), local.y);
		float bib = length(vec2(p.x, (p.y + 0.96) * 1.12));
		// Short tufts along the cream cheek boundary.
		bib += smoothstep(0.32, 0.58, p.x) * 0.034 * sin(46.0 * p.x + 12.0 * p.y);
		c = mix(c, vec3(1.0, 0.65, 0.19), 0.36 * smoothstep(0.22, 0.87, p.y));
		c = mix(vec3(1.0, 0.91, 0.74), c, smoothstep(0.89, 0.91, bib));
		float cheek_dist = length((p - vec2(0.57, -0.19)) * vec2(5.2, 8.8));
		c = mix(c, vec3(1.0, 0.27, 0.35), blush * 0.78 * (1.0 - smoothstep(0.22, 1.0, cheek_dist)));
		float streak = min(length(vec2(p.x * 12.0, (p.y - 0.95) * 1.83)),
			length(vec2((p.x - 0.21 - p.y * 0.12) * 13.0, (p.y - 0.96) * 2.2)));
		float cheek = length(vec2((p.x - 1.0) * 4.7, (abs(p.y + 0.02) - 0.14) * 17.0));
		c = mix(vec3(0.68, 0.135, 0.042), c, smoothstep(0.91, 1.04, min(streak, cheek)));
	}
	if (pattern == 2) {
		c = mix(c, vec3(1.0, 0.91, 0.74), smoothstep(0.48, 0.51, local.z - local.y * 0.38));
	}
	if (pattern == 3) {
		if (local.y > 0.81) {
			c = vec3(1.0, 0.91, 0.74);
		} else if (fract(local.y * 4.0) > 0.63) {
			c = vec3(0.68, 0.135, 0.042);
		}
	}
	float light = dot(normalize(NORMAL), normalize(vec3(-0.48, 0.78, 0.53)));
	float shade = smoothstep(-0.09, -0.045, light);
	vec3 tint = mix(vec3(0.87, 0.61, 0.63), vec3(1.0), shade);
	if (pattern == 2) {
		// Collar and chin occlusion on the chest.
		c *= mix(vec3(1.0), vec3(0.79, 0.60, 0.55), smoothstep(0.23, 0.53, local.y));
		float bell = length((local.xy - vec2(0.0, 0.45)) * vec2(3.9, 4.2));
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
		float crease = abs(abs(local.x) - 0.30 + 0.09 * local.y);
		float toes = (1.0 - smoothstep(0.012, 0.085, crease)) * smoothstep(0.74, 0.92, -local.y);
		c = mix(c, vec3(0.53, 0.27, 0.17), toes * 0.54 * (1.0 - reveal));
	}
	if (pattern == 5) {
		float grain = sin(local.y * 29.0 + sin(local.x * 7.0) + 0.65 * sin(local.x * 15.0));
		c *= 0.91 + 0.025 * grain + 0.18 * smoothstep(0.72, 0.93, local.y);
		c *= 0.84 + 0.16 * smoothstep(-0.96, -0.76, local.y);
	}
	if (pattern == 5 && NORMAL.y > 0.5) {
		vec2 d = abs(stage_pos.xz - vec2(0.38, 1.24)) - vec2(1.0, 0.32);
		float keyboard = length(max(d, vec2(0.0)));
		float stand = length((stage_pos.xz - vec2(-1.49, 0.9)) * vec2(0.7, 1.0));
		c *= 0.62 + 0.38 * smoothstep(0.0, 0.21, min(keyboard, stand - 0.21));
	}
	if (pattern == 6) {
		float bevel = smoothstep(0.73, 0.97, max(abs(local.x), abs(local.z)));
		c *= 0.82 + 0.18 * smoothstep(-0.8, 0.7, local.y) - bevel * 0.07;
		float press = smoothstep(0.002, 0.035, 0.49 - MODEL_MATRIX[3].y);
		c = mix(c, vec3(1.0, 0.65, 0.22), press * 0.55);
		vec2 dx = abs(vec2(stage_pos.x) - paw_contacts.xy);
		vec2 contact = (1.0 - smoothstep(vec2(0.66), vec2(1.02), paw_contacts.zw))
			* (1.0 - smoothstep(vec2(0.08), vec2(0.36), dx));
		c *= 1.0 - 0.32 * max(contact.x, contact.y);
	}
	vec3 sheen = vec3(0.09, 0.055, 0.025) * smoothstep(0.94, 0.96, light);
	if (pattern >= 1 && pattern <= 4) {
		vec3 n = normalize(NORMAL);
		tint *= mix(vec3(0.99, 0.89, 0.82), vec3(1.0), smoothstep(0.43, 0.48, light));
		sheen += vec3(0.19, 0.13, 0.07) * (1.0 - smoothstep(0.08, 0.38, n.z));
	}
	if (pattern == 1) {
		float chin = smoothstep(0.47, 0.92, -local.y);
		c *= mix(vec3(1.0), vec3(0.96, 0.81, 0.74), chin);
	}
	if (pattern == 2) {
		float arm = length((vec2(abs(local.x), local.y) - vec2(0.77, -0.14)) * vec2(3.4, 1.8));
		c *= 0.77 + 0.23 * smoothstep(0.28, 1.0, arm);
	}
	if (pattern == 1 || pattern == 2 || (pattern >= 4 && pattern <= 6)) {
		vec3 to_panel = vec3(-1.49, 1.15, 1.35) - stage_pos;
		vec3 incoming = mat3(VIEW_MATRIX) * normalize(to_panel);
		float bounce = max(dot(normalize(NORMAL), incoming), 0.0);
		float falloff = 1.0 - smoothstep(1.3, 3.2, length(to_panel));
		float pool = bounce * falloff;
		c *= 1.0 - 0.45 * length(screen_light) * pool;
		sheen += screen_light * pool * 1.4;
	}
	if (pattern == 7) {
		// Keep catchlights inside the moving upper lid.
		float lid = 1.03 - lid_drop - 0.23 * local.x * local.x;
		if (local.y > lid) {
			discard;
		}
		vec2 uv = local.xy - look;
		float iris = smoothstep(pupil, pupil + 0.1, length(uv)) * (1.0 - smoothstep(0.83, 0.94, length(local.xy)));
		float amber = smoothstep(-0.12, 0.83, -local.y);
		c = mix(vec3(0.029, 0.012, 0.028), mix(pigment, vec3(0.74, 0.28, 0.055), amber), iris);
		sheen = screen_light * iris * amber * 0.62;
		float glint = 1.0 - smoothstep(0.21, 0.28, length((uv - vec2(-0.29, 0.32)) * vec2(1.0, 1.35)));
		glint += 1.0 - smoothstep(0.072, 0.14, length((uv - vec2(0.34, -0.29)) * vec2(1.0, 1.35)));
		c = mix(c, vec3(1.0, 0.96, 0.9), glint) * (1.0 - smoothstep(lid - 0.14, lid, local.y));
		tint = vec3(1.0);
	}
	ALBEDO = c * tint + sheen;
}
