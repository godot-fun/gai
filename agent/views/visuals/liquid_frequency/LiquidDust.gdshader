shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Silver dust streams. Stateless: every particle's orbit is an analytic function of an *integrated*
// phase uniform (the effect accumulates speed × dt on the CPU), so speed changes with the text
// stream never jump. Each particle is a thin quad stretched between its current and a slightly
// earlier orbit position — a short light trail. Ported from the reference's `fx.ts`.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

uniform float u_phase = 0.0;
uniform float u_trail = 0.05;
uniform float u_explode = 0.0;
uniform float u_sing = 0.0;
uniform float u_width = 0.009;
uniform float u_intensity = 1.0;
// Trails are drawn over the chat rather than added to it, so the glow needs a little more punch.
const float DUST_GAIN = 2.6;

varying vec2 v_uv;
varying float v_bright;
varying vec3 v_world;

vec3 dust_pos(vec4 s, float ph) {
	float group = floor(s.w * 3.0);
	float r = 1.55 + s.x * s.x * 2.1;
	float speed = (0.35 + 0.65 * s.y) * 1.3 / sqrt(r);
	float a = s.z * 6.2832 + ph * speed * (group == 1.0 ? -1.0 : 1.0);
	vec3 p = vec3(cos(a) * r, (s.y - 0.5) * 0.08 * r, sin(a) * r);
	p.yz = lf_rot2(0.22 + group * 0.32) * p.yz;
	p.xy = lf_rot2(group * 0.45 - 0.3) * p.xy;
	p += 0.08 * sin(p.yzx * 1.3 + ph * 0.25 + s.w * 6.0);

	// SINGULARITY: spiral infall towards the core, respawning at the rim
	float cyc = fract(s.x + ph * 0.045 * (0.5 + s.y));
	float rin = mix(3.9, 0.42, cyc * cyc) * (1.0 - 0.6 * u_collapse);
	float ai = s.z * 6.2832 + ph * 1.6 / rin;
	vec3 pin = vec3(cos(ai) * rin, (s.y - 0.5) * 0.08 * rin, sin(ai) * rin);
	pin.yz = lf_rot2(0.32) * pin.yz;
	return mix(p, pin, u_sing);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 p0 = dust_pos(seed, u_phase);
	vec3 p1 = dust_pos(seed, u_phase - u_trail * (0.6 + seed.y));
	vec3 out0 = normalize(p0) * u_explode * (0.5 + seed.x * 1.5);
	p0 += out0;
	p1 += out0 * 0.93;
	vec4 c0 = VIEW_MATRIX * vec4(p0, 1.0);
	vec4 c1 = VIEW_MATRIX * vec4(p1, 1.0);
	vec3 axis = c0.xyz - c1.xyz;
	float len = length(axis);
	vec3 dir = len > 1e-5 ? axis / len : vec3(1.0, 0.0, 0.0);
	vec3 side = normalize(cross(dir, normalize(c0.xyz)) + vec3(1e-5)) * u_width * (0.6 + seed.w * 0.8);
	vec3 vp = mix(c1.xyz, c0.xyz, VERTEX.x + 0.5) + side * VERTEX.y;
	v_uv = VERTEX.xy + 0.5;
	float tw = 0.55 + 0.45 * sin(u_time * (3.0 + seed.z * 9.0) + seed.x * 40.0);
	v_bright = tw * (0.35 + seed.y * 0.65);
	v_world = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
}

void fragment() {
	float across = 1.0 - abs(v_uv.y * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.85, v_uv.x) * smoothstep(1.0, 0.92, v_uv.x);
	float a = clamp(across * across * along * v_bright * u_intensity, 0.0, 1.0);
	if (liquid_occludes(v_world)) {
		discard;
	}
	// The overlay composites the sculpture viewport over the chat, so a pure additive glow would
	// contribute no coverage and vanish. The trail is therefore drawn `over` with its own strength
	// as alpha — over a dark chat it reads as the reference's additive streak, and over a light one
	// it brightens the prose instead of hiding it. The colour is encoded like the metal so the
	// grading pass decodes it back into linear light.
	ALBEDO = pow(clamp(vec3(0.82, 0.88, 1.0) * DUST_GAIN / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	ALPHA = a;
}
