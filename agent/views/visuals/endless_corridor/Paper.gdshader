shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"

uniform vec2 tilt;
uniform vec2 eye;
uniform float wing_angle;
varying vec3 crease;

void vertex() {
	vec3 target = CUSTOM0.xyz;
	if (CUSTOM0.w > 0.5) {
		target.y += abs(target.z) * sin(wing_angle);
		target.z *= cos(wing_angle);
	}
	float unfold = smoothstep(0.025, 0.29, takeoff.x);
	crease = mix(VERTEX, target, unfold);
	VERTEX = crease * (1.0 - smoothstep(0.645, 0.88, takeoff.x));
	VERTEX.y = (VERTEX.y + dot(tilt, VERTEX.xz) + takeoff.y) * UV.y;
	// Keep perspective across each wing. Subtract the projected centre
	// and pack the two views vertically without a second mesh or draw.
	vec4 pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * pos;
	vec2 center = MODELVIEW_MATRIX[3].xy + vec2(0.0, UV.y * takeoff.y) - eye;
	clip.xy = ((pos.xy - eye) * -MODELVIEW_MATRIX[3].z - center * clip.w) / paper_radius();
	clip.y = 0.5 * (clip.y + UV.y * clip.w) * sign(PROJECTION_MATRIX[1][1]);
	POSITION = clip;
}

void fragment() {
	float edge = min(min(COLOR.r, COLOR.g), COLOR.b);
	float seam = 1.0 - smoothstep(0.0, max(0.001, fwidth(edge)), edge);
	float flecks = texture(grain, (crease.xy + crease.zy * 0.21) * 4.0).r;
	vec3 ivory = day ? vec3(0.98, 0.44, 0.14) : vec3(1.0, 0.81, 0.48);
	vec3 shadow = day ? vec3(0.48, 0.075, 0.027) : vec3(0.74, 0.23, 0.047);
	float light = 0.0;
	int face = int(UV.x + 0.5);
	if (face == 0) {
		light = 0.76;
	} else if (face == 1) {
		light = crease.x > 0.0 ? 0.37 : 0.93;
	} else if (face == 2) {
		light = crease.x > 0.0 ? 0.64 : 1.24;
	} else {
		light = 0.35;
	}
	float flight = smoothstep(0.025, 0.29, takeoff.x);
	if (face == 0 || face == 4) {
		float wing = crease.x + 0.28 * abs(crease.z) / cos(wing_angle);
		float sheen = wing > 0.0 ? 1.13 : 0.52;
		sheen += 0.21 * sin(wing_angle) + (face == 4 ? 0.06 : -0.17);
		light = mix(light, sheen, flight);
	} else if (face == 1) {
		light = mix(light, 0.94, flight);
	}
	vec3 paper_light = mix(shadow, ivory, light);
	paper_light *= 0.78 + 0.25 * flecks + 0.29 * min(crease.y, 0.65);
	paper_light += (day ? 0.39 : 0.76) * brass_light() * seam;
	paper_light += beacon() * (activity.y * 0.11 + 0.21 * pulse(-NODE_POSITION_WORLD.z));
	ALBEDO = paper_light;
}
