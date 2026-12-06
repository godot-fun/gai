shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

// Raymarched liquid chrome, rendered inside a bounding sphere so the fragment shader can trace the
// analytic entry and exit of the field. The SDF, the studio environment and the mode blending all
// live in the two includes below; this pass only marches, shades and anti-aliases the silhouette.
//
// Depth: the Compatibility renderer cannot write a custom fragment depth, so this pass does not
// try to. It is drawn before every other surface of the effect (render_priority 0) and the surfaces
// that must fall behind it ask [method liquid_occludes] instead — see LiquidSdf.gdshaderinc.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

uniform float u_bound = 2.5;
// One screen pixel in world units at unit distance, for the silhouette anti-aliasing.
uniform float u_pixel = 0.001;
uniform float u_mode_bounce : hint_range(0.0, 1.0) = 1.0;
// Raymarch step budget; a uniform with a constant loop bound keeps one compiled shader per tier.
uniform int u_steps = 96;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 trace_normal(vec3 p, float e) {
	const vec2 k = vec2(1.0, -1.0);
	return normalize(
		k.xyy * liquid_map(p + k.xyy * e) +
		k.yyx * liquid_map(p + k.yyx * e) +
		k.yxy * liquid_map(p + k.yxy * e) +
		k.xxx * liquid_map(p + k.xxx * e));
}

float trace_ao(vec3 p, vec3 n) {
	float occ = 0.0;
	float sca = 1.0;
	for (int i = 0; i < 4; i++) {
		float h = 0.03 + 0.12 * float(i);
		float d = liquid_map(p + n * h);
		occ += (h - d) * sca;
		sca *= 0.8;
	}
	return clamp(1.0 - 1.6 * occ, 0.0, 1.0);
}

void fragment() {
	vec3 ro = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(v_world - ro);
	float b = dot(ro, rd);
	float c = dot(ro, ro) - u_bound * u_bound;
	float h = b * b - c;
	if (h < 0.0) {
		discard;
	}
	h = sqrt(h);
	float t = max(-b - h, 0.0);
	float t_end = -b + h;

	float best = 1e9;
	float t_best = t;
	bool hit = false;
	for (int i = 0; i < 128; i++) {
		if (i >= u_steps) {
			break;
		}
		float d = liquid_map(ro + rd * t);
		if (d < 0.0015 * t) {
			hit = true;
			break;
		}
		float ratio = d / t;
		if (ratio < best) {
			best = ratio;
			t_best = t;
		}
		t += d;
		if (t > t_end) {
			break;
		}
	}
	float alpha = 1.0;
	if (!hit) {
		alpha = 1.0 - smoothstep(0.0, u_pixel * 2.5, best);
		if (alpha < 0.004) {
			discard;
		}
		t = t_best;
	}

	vec3 p = ro + rd * t;
	vec3 n = trace_normal(p, 0.0012 + 0.0003 * t);
	vec3 po = u_rot * p;

	// high-frequency shimmer from the stream activity, as a normal perturbation
	float mv = u_treble * 0.1 + u_charge * 0.16;
	n = normalize(n + mv * 0.3 * vec3(
		sin(po.y * 48.0 + u_time * 30.0),
		sin(po.z * 51.0 - u_time * 27.0),
		sin(po.x * 46.0 + u_time * 33.0)));

	float occ = trace_ao(p, n);
	float NoV = clamp(dot(n, -rd), 0.0, 1.0);
	vec3 col = lf_chrome(n, rd, 0.02, mix(1.0, occ, 0.85));

	if (u_mode_bounce > 0.5) {
		// second-bounce self reflection: the chrome reflects its own other side
		vec3 r = reflect(rd, n);
		float t2 = 0.03;
		bool hit2 = false;
		for (int i = 0; i < 24; i++) {
			float d = liquid_map(p + r * t2);
			if (d < 0.002) {
				hit2 = true;
				break;
			}
			t2 += d;
			if (t2 > 2.6) {
				break;
			}
		}
		if (hit2) {
			vec3 p2 = p + r * t2;
			vec3 n2 = trace_normal(p2, 0.003);
			vec3 c2 = lf_chrome(n2, r, 0.05, 0.75) * lf_chrome_f(n, rd);
			col = mix(col, c2 * occ, 0.9);
		}
	}

	// inner energy veins: charge before the burst, always alive in the singularity
	float vt = u_time * 0.6;
	float v = abs(sin(po.x * 5.0 + sin(po.y * 4.0 + vt)) * sin(po.y * 6.0 + sin(po.z * 5.0 - vt)) * sin(po.z * 5.5 + sin(po.x * 4.5 + vt * 1.3)));
	float veins = smoothstep(0.045, 0.0, v);
	float glow = u_charge + u_mode_w.w * (0.2 + u_energy * 0.6 + u_kick * 0.5) + u_heat * 0.3;
	vec3 e_col = mix(vec3(0.74, 0.86, 1.0), u_accent, 0.4);
	col += e_col * veins * glow * 5.5;
	col += e_col * u_mode_w.w * pow(NoV, 3.0) * (0.5 + u_energy * 1.4 + u_kick * 2.0) * (1.0 + u_collapse * 4.0);
	col += vec3(1.0, 0.93, 0.86) * (u_heat * 1.2 + u_charge * 0.5) * pow(1.0 - NoV, 3.0);

	// The Compatibility renderer writes unshaded ALBEDO straight into an LDR target, so the linear
	// value is gamma encoded here and decoded again by the grading pass.
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	ALPHA = alpha;
}
