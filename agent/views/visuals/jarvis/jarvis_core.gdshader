shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back;

#include "jarvis_field.gdshaderinc"

varying vec3 sphere;

void vertex() {
	sphere = NORMAL;
	VERTEX *= smoothstep(0.0, 0.32, deployment);
	VERTEX *= 1.0 + 0.028 * sin(motion.y * 3.0) + 0.08 * exp2(-5.0 * wave.w);
}

void fragment() {
	vec3 p = normalize(sphere);
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float t = motion.y * 0.72;
	float twist = t + 0.86 * p.z;
	p.xy = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * p.xy;
	// Advect three crossing sets of filaments over the curved surface.
	vec3 q = p * 3.0;
	for (int i = 0; i < 3; i++) {
		q += 0.54 * sin(q.yzx * 1.55 + t) + 0.35 * cos(q.zxy * 1.95 - t * 0.68);
	}
	vec3 angles = q * vec3(2.6, 2.9, 3.1);
	// Filter each thread by its phase derivative to avoid shimmering at the limb.
	vec3 width = max(vec3(0.105), fwidth(angles) * 0.55);
	vec3 d = abs(sin(angles)) / width;
	vec3 filaments = exp2(-d * d) * (0.105 / width);
	float arc = max(filaments.x, max(filaments.y, filaments.z));
	float rim = pow(1.0 - facing, 1.8);
	float hot = pow(facing, 12.0);
	float field = sin(q.y + q.x * 0.55 + t) * 0.5 + 0.5;
	vec3 base = mix(secondary.rgb, primary.rgb, field);
	vec3 plasma = base * (0.21 + 0.43 * field + 0.99 * arc + 0.72 * hot + 1.4 * rim);
	plasma += mix(secondary.rgb, vec3(1.0), 0.55) * exp2(-18.0 * sq(facing - 0.35)) * 0.42;
	plasma += vec3(1.0) * (0.55 * arc + 0.6 * rim + 0.84 * hot);
	plasma += primary.rgb * 0.55 * exp2(-5.0 * wave.w);
	ALBEDO = plasma;
}
