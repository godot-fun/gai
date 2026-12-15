shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_current.gdshaderinc"

varying vec3 hue;
varying float brightness;
varying vec3 thread;
varying float crest;

void vertex() {
	float a = TAU * UV.x;
	vec2 fiber = INSTANCE_CUSTOM.xy;
	float leader = 1.0 - step(0.001, fiber.x);
	fiber.y = mix(fiber.y, 0.2, leader);
	float unfold = smoothstep(0.20, 0.86, deployment);
	vec3 p = orbit_bounds(orbit_position(a, fiber) * unfold);
	vec3 ahead = orbit_bounds(orbit_position(a + 0.002, fiber) * unfold);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(p, 1.0);
	vec4 tangent = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(ahead - p, 0.0);
	vec2 d = (tangent.xy * clip.w - clip.xy * tangent.w) * VIEWPORT_SIZE;
	vec2 normal = vec2(d.y, -d.x) / max(length(d), 0.00001);
	float resolution = max(0.7, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 850.0);
	crest = current_strength(a);
	float extent = resolution * (2.35 + 11.0 * leader);
	clip.xy += normal * extent * UV.y * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
	float z = (MODEL_MATRIX * vec4(p, 1.0)).z;
	float weight = 0.31 + 0.69 * smoothstep(-0.92, 0.89, z);
	float charge = 0.5 + 0.5 * sin(a * 4.0 - direction * motion.y * 1.61 + 17.0 * fiber.y);
	float lane = 0.4 + 0.6 * INSTANCE_CUSTOM.z;
	float width = 0.19 + 0.21 * lane + 0.41 * leader + crest * (0.16 + 0.48 * leader);
	brightness = (0.065 + 0.43 * crest + 0.145 * charge) * lane + 0.32 * leader;
	brightness *= weight * smoothstep(0.46, 0.82, deployment) * (direction > 0.0 ? 1.0 : 0.75);
	thread = vec3(UV.y * extent, width * resolution, leader);
	hue = current_hue(a, INSTANCE_CUSTOM.w);
}

void fragment() {
	float v = abs(thread.x);
	float line = 1.0 - smoothstep(max(0.0, thread.y - 0.47), thread.y + 0.53, v);
	float glow = exp2(-v / (thread.y * 2.5)) * thread.z;
	float shine = min(1.0, crest * (0.34 + 0.44 * thread.z));
	vec3 flash = light_theme ? 0.36 * hue : vec3(1.0);
	// Each crest is led by a solid bead. Wrap its trail through the mesh seam.
	float gap = fract(0.5 - direction * orbit_angle(TAU * UV.x) / TAU) - 0.5;
	float tip = exp2(-sq(gap * 84.0) - sq(v / (thread.y * 5.0)));
	float tail = exp2(-13.0 * abs(gap) - v / (thread.y * 2.0)) * smoothstep(-0.008, 0.012, gap);
	float trace = (tip + 1.2 * tail) * thread.z;
	vec3 head = direction > 0.0 ? signal_color.rgb : primary.rgb;
	ALBEDO = mix(mix(hue, head, min(1.0, trace)), flash, line * shine);
	ALPHA = min(1.0, brightness * (line + 0.42 * glow + trace));
}
