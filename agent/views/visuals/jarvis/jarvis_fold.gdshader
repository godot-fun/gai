shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled;

#include "jarvis_metal.gdshaderinc"

// Project the sixteen corners of a four-dimensional cube. The same rotation
// and perspective divide are used for a joint and every rod that meets it.
uniform bool joints;
varying float side;
varying float flash;
varying vec3 point;
varying float depth;

vec3 project_corner(int corner) {
	vec4 p = vec4(float(corner & 1), float((corner >> 1) & 1), float((corner >> 2) & 1), float((corner >> 3) & 1)) - 0.5;
	float t = motion.y * 0.27;
	p.xw = turn(1.4 * t) * p.xw;
	p.yz = turn(t) * p.yz;
	p.zw = turn(0.76 * t + 0.5) * p.zw;
	p.xy = turn(-0.51 * t + 0.17) * p.xy;
	p.xyz *= 0.919 / (1.0 - 0.31 * p.w);
	p.z -= 0.084;
	return p.xyz;
}

void vertex() {
	int a = int(INSTANCE_CUSTOM.x);
	int b = int(INSTANCE_CUSTOM.y);
	float u = joints ? 0.0 : UV.x;
	vec3 start = project_corner(a);
	vec3 end = project_corner(b);
	float gate = behavior.x * (1.0 - form.w) * smoothstep(0.62, 0.94, deployment);
	point = mix(start, end, u);
	float d = length(point.xy) / (1.0 - point.z / camera_distance);
	gate *= smoothstep(0.32, 0.51, d);
	float spark = 0.5 + 0.5 * sin(motion.y * 1.5 + float(a + b) * 0.41 - 4.2 * u);
	flash = sq(sq(spark));
	vec3 offset;
	if (joints) {
		offset = VERTEX * (0.018 + 0.006 * flash);
	} else {
		vec3 axis = safe_unit(end - start);
		vec3 along = safe_unit(cross(axis, vec3(0.0, 0.0, 1.0)));
		NORMAL = cos(TAU * UV.y) * along + sin(TAU * UV.y) * cross(axis, along);
		offset = NORMAL * (0.0032 + 0.0018 * flash);
	}
	side = float((a ^ b) >> 3);
	VERTEX = point + offset * gate;
	depth = depth_light(point);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float reflection = abs(dot(n, VIEW));
	vec3 tint = mix(primary.rgb, ICE, 0.42 + 0.25 * flash);
	tint = mix(tint, CHAMPAGNE, side * 0.84);
	vec3 paint = metal(n, VIEW, point, 0.17, side);
	vec3 light = tint * (0.36 + 0.51 * reflection + 0.27 * flash);
	if (joints) {
		light += ICE * (0.47 + 0.42 * flash) * sq(sq(reflection));
	}
	ALBEDO = finish_light((paint * 0.4 + light) * (0.54 + 0.46 * depth));
}
