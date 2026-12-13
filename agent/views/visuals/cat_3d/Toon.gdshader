shader_type spatial;
render_mode unshaded;

uniform vec3 pigment : source_color;
uniform int pattern = 0;
varying vec3 local;

#include "Tail.gdshaderinc"

void vertex() {
	local = VERTEX;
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
	ALBEDO = c * tint + vec3(0.09, 0.055, 0.025) * smoothstep(0.94, 0.96, light);
}
