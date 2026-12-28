shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://agent/views/visuals/murmuration/MurmurationRig.gdshaderinc"

uniform vec4 stroke; // continuous phase, power, steering, elapsed time
uniform vec3 plume : source_color = vec3(0.09, 0.79, 0.78);
uniform vec3 twilight : source_color = vec3(0.24, 0.36, 0.83);
uniform vec4 left_wing;
uniform vec4 right_wing;
uniform float sun;
uniform bool ink;
uniform vec3 light_dir = vec3(0.31, 0.60, 0.736);

uniform sampler2D sun_map : filter_nearest, repeat_disable;
uniform mat3 from_sun;

varying vec3 shadow_coord;
varying vec3 rest;
varying flat int part;
varying flat float serial;

void vertex() {
	rest = VERTEX;
	part = int(round(UV2.x));
	serial = UV2.y;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	vec3 axis = TANGENT;
	pose_with_axis(p, n, axis, UV, part, serial, stroke, left_wing, right_wing);
	shadow_coord = (from_sun * p) * vec3(1.0, -1.0, 1.0) / 2.64 + 0.5;
	VERTEX = p;
	NORMAL = normalize(n);
	TANGENT = axis;
}

// Soft percentage-closer filtering over the orthographic depth from the sun.
// The fill and transmitted light remain visible when one wing shades the body.
float visibility(float facing) {
	float shade = 0.0;
	float texel = 1.0 / float(textureSize(sun_map, 0).x);
	float bias = texel * (0.71 + 1.83 * (1.0 - facing));
	for (int i = 0; i < 13; i++) {
		float angle = float(i) * 2.39996323;
		vec2 offset = vec2(cos(angle), sin(angle)) * sqrt(float(i)) * texel * 0.56;
		vec2 encoded = textureLod(sun_map, shadow_coord.xy + offset, 0.0).rg;
		float height = encoded.r + encoded.g / 255.0;
		shade += smoothstep(bias, bias * 2.0, height - shadow_coord.z);
	}
	return 1.0 - shade / 13.0;
}

#define CLOSE_PASS
#include "res://agent/views/visuals/murmuration/MurmurationPlumage.gdshaderinc"
