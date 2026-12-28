shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://agent/views/visuals/murmuration/MurmurationRig.gdshaderinc"
#include "res://agent/views/visuals/murmuration/MurmurationLight.gdshaderinc"

uniform sampler2D joints : filter_nearest, repeat_disable;
uniform float duet;

varying vec3 rest;
varying flat int part;
varying flat float serial;
varying vec3 sight;
varying flat vec3 plume;
varying flat vec3 twilight;
varying flat float sun;
varying flat vec3 light_dir;

void vertex() {
	int i = INSTANCE_ID;
	vec4 stroke = texelFetch(joints, ivec2(0, i), 0);
	vec4 left = texelFetch(joints, ivec2(1, i), 0);
	vec4 right = texelFetch(joints, ivec2(2, i), 0);
	vec4 track = texelFetch(joints, ivec2(3, i), 0);
	float tag = track.x;
	float depth = track.y;
	float heading = track.z;
	float phase = TAU * fract(0.618034 * float(i) + tag * 5.7);
	rest = VERTEX;
	part = int(round(UV2.x));
	serial = UV2.y;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	vec3 axis = TANGENT;
	pose_with_axis(p, n, axis, UV, part, serial, stroke, left, right);
	mat2 bank = turn(-0.92 * track.w + 0.41 * sin(phase + 1.64 * motion.x + tag * 7.6));
	mat2 pitch = turn(0.31 * sin(phase + 0.97 * motion.x) + 0.067 * cos(stroke.x));
	p.yz = bank * p.yz;
	n.yz = bank * n.yz;
	axis.yz = bank * axis.yz;
	p.zx = pitch * p.zx;
	n.zx = pitch * n.zx;
	axis.zx = pitch * axis.zx;
	sight = vec3(0.0, 0.0, 5.8) - p;
	p.xy *= 5.8 / (5.8 - p.z);
	VERTEX = p;
	NORMAL = normalize(n);
	TANGENT = axis;
	vec3 tint = plumage(tag, track.w, depth, phase / TAU, sunset(tag));
	vec3 companion = tag < 0.5 ? plume_color.rgb : sun_color.rgb;
	tint = mix(tint, plume_color.rgb, 0.46);
	plume = mix(tint, mix(companion, pearl_color.rgb, 0.33 * depth * phase / TAU), duet * 0.82);
	twilight = mix(shadow_color.rgb * vec3(0.61, 0.67, 0.85), plume, 0.18);
	twilight = mix(twilight, sun_color.rgb * vec3(0.89, 0.61, 0.47), duet * step(0.5, tag));
	sun = 0.099 + 0.086 * cos(0.69 * motion.x + phase) + 0.53 * sunset(tag);
	light_dir = vec3(sin(heading + 0.46) * 0.62, cos(heading + 0.46) * 0.62, 0.78);
}

#include "res://agent/views/visuals/murmuration/MurmurationPlumage.gdshaderinc"
