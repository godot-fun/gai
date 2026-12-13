shader_type spatial;
render_mode unshaded;

uniform vec3 pigment : source_color;
uniform int pattern = 0;
uniform float screen_light = 0.0;
uniform vec2 paw_height;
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
		c = mix(vec3(1.0, 0.91, 0.74), c, smoothstep(0.89, 0.91, bib));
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
	}
	if (pattern == 5 && NORMAL.y > 0.5) {
		vec2 d = abs(stage_pos.xz - vec2(0.38, 1.24)) - vec2(1.0, 0.32);
		float keyboard = length(max(d, vec2(0.0)));
		float stand = length((stage_pos.xz - vec2(-1.49, 0.9)) * vec2(0.7, 1.0));
		c *= 0.62 + 0.38 * smoothstep(0.0, 0.21, min(keyboard, stand - 0.21));
	}
	if (pattern == 6) {
		vec2 dx = abs(vec2(stage_pos.x) - vec2(-0.14, 0.90));
		vec2 contact = (1.0 - smoothstep(vec2(0.66), vec2(1.02), paw_height))
			* (1.0 - smoothstep(vec2(0.08), vec2(0.36), dx));
		c *= 1.0 - 0.32 * max(contact.x, contact.y);
	}
	vec3 sheen = vec3(0.09, 0.055, 0.025) * smoothstep(0.94, 0.96, light);
	if (pattern >= 1 && pattern <= 4) {
		vec3 n = normalize(NORMAL);
		tint *= mix(vec3(0.99, 0.89, 0.82), vec3(1.0), smoothstep(0.43, 0.48, light));
		sheen += vec3(0.19, 0.13, 0.07) * (1.0 - smoothstep(0.08, 0.38, n.z));
		float bounce = max(dot(n, normalize(vec3(-0.75, -0.52, 0.4))), 0.0);
		sheen += vec3(0.008, 0.07, 0.16) * screen_light * bounce * bounce;
	}
	ALBEDO = c * tint + sheen;
}
