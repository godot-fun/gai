// World composite: black hole (optionally smeared radially as the camera dives),
// the space-time tunnel past the horizon, the wormhole mouth opening onto the
// parallel universe, and the implosion used when reality is rebuilt.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D bh_tex : filter_linear, repeat_disable;
uniform sampler2D uni_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float u_bh_mix = 1.0;
uniform float u_uni_mix = 0.0;
uniform float u_streak = 0.0;
uniform float u_tunnel = 0.0;
uniform float u_travel = 0.0;
uniform float u_hue = 0.0;
uniform float u_aperture = 0.0;
uniform float u_implode = 0.0;
uniform float u_time = 0.0;
uniform float u_aspect = 1.777;
uniform vec2 u_bh_uv = vec2(0.5);
uniform float u_res_y = 720.0;

vec3 tunnel_palette(float k, float hue) {
	vec3 gold_a = vec3(1.0, 0.42, 0.08);
	vec3 gold_b = vec3(1.0, 0.74, 0.36);
	vec3 violet = vec3(0.42, 0.16, 1.0);
	vec3 cyan = vec3(0.2, 0.62, 1.0);
	vec3 a = mix(gold_a, violet, smoothstep(0.15, 0.75, hue));
	vec3 b = mix(gold_b, cyan, smoothstep(0.35, 1.0, hue));
	return mix(a, b, k);
}

float streaks(float ang, float z, float travel, float lod) {
	float u = ang / EH_TAU;
	float s1 = textureLod(noise_tex, vec2(u * 36.0, z * 0.020 - travel * 0.11), lod).b;
	float s2 = textureLod(noise_tex, vec2(u * 11.0 + 0.37, z * 0.012 - travel * 0.07), lod).r;
	return smoothstep(0.6, 0.78, s1) * 2.2 + smoothstep(0.58, 0.8, s2) * 0.7;
}

vec3 tunnel(vec2 p, float shift_r) {
	float r = length(p) * shift_r;
	float ang = atan(p.y, p.x);
	float z = 1.0 / max(r, 0.015);
	float twist = z * 0.045 + u_travel * 0.25;
	ang += twist;
	// mip level from the true per-pixel footprint (angular and depth directions)
	float du = 36.0 * 512.0 / (EH_TAU * max(r, 0.01) * u_res_y);
	float dv = 0.02 * 512.0 / (max(r * r, 1e-4) * u_res_y);
	float lod = clamp(log2(max(max(du * 0.3, dv * 0.5), 1.0)), 0.0, 8.0);
	float s = streaks(ang, z, u_travel, lod);
	float neb = textureLod(noise_tex, vec2(ang / EH_TAU * 3.0, z * 0.05 - u_travel * 0.04), lod + 1.0).r;
	float k = textureLod(noise_tex, vec2(ang / EH_TAU * 7.0, 0.31), 0.0).g;
	vec3 col = tunnel_palette(k, u_hue) * s * 0.75;
	col += tunnel_palette(0.2, u_hue) * neb * neb * 0.16;
	// time-distortion pulses rushing past
	float ring = exp(-pow((fract(z * 0.035 - u_travel * 0.35) - 0.5) * 9.0, 2.0));
	col += tunnel_palette(0.8, u_hue) * ring * 0.35 * smoothstep(1.0, 6.0, z);
	// fog towards the far end, bright throat at the centre
	col *= smoothstep(0.0, 0.08, r) * (0.35 + 0.65 * smoothstep(0.9, 0.15, r));
	col += mix(vec3(1.0, 0.7, 0.4), vec3(0.75, 0.85, 1.0), u_hue) * exp(-r * 11.0) * 0.9;
	return col;
}

void fragment() {
	vec2 c = vec2(0.5);
	vec2 p = (UV - c) * vec2(u_aspect, 1.0);
	float r = length(p);
	vec3 col = vec3(0.0);
	float fg_a = 0.0;

	if (u_bh_mix > 0.001) {
		fg_a = texture(bh_tex, UV).a * u_bh_mix * (1.0 - u_streak);
		vec3 b;
		if (u_streak > 0.002) {
			// radial zoom smear towards the dive point: bright features stretch outward
			b = vec3(0.0);
			for (int i = 0; i < 18; i++) {
				float s = 1.0 - u_streak * 0.42 * (float(i) / 17.0);
				b += texture(bh_tex, u_bh_uv + (UV - u_bh_uv) * s).rgb;
			}
			b /= 18.0;
		} else {
			b = texture(bh_tex, UV).rgb;
		}
		col += b * u_bh_mix;
	}

	if (u_tunnel > 0.001) {
		// chromatic separation of the tunnel streaks
		vec3 t;
		t.r = tunnel(p, 1.0).r;
		t.g = tunnel(p, 1.012).g;
		t.b = tunnel(p, 1.026).b;
		col += t * u_tunnel;
	}

	if (u_uni_mix > 0.001) {
		vec2 uv = UV;
		float inside = 1.0;
		float rim = 0.0;
		if (u_aperture < 1.9) {
			float R = max(u_aperture, 1e-3);
			inside = 1.0 - smoothstep(R * 0.93, R, r);
			float k = clamp(r / R, 0.0, 1.0);
			// the wormhole mouth refracts the universe behind it like a fisheye
			uv = c + (UV - c) * mix(0.42, 1.0, k * k);
			rim = exp(-pow((r - R) / (0.012 + R * 0.05), 2.0));
		}
		if (u_implode > 0.001) {
			float k = u_implode;
			float pull = 1.0 + k * k * 6.0 / (r * 3.0 + 0.25);
			float sw = k * k * 2.6 / (r * 5.0 + 0.3);
			vec2 q = (UV - c) * pull;
			q = mat2(vec2(cos(sw), sin(sw)), vec2(-sin(sw), cos(sw))) * q;
			uv = c + q;
		}
		vec3 u = texture(uni_tex, uv).rgb;
		if (u_implode > 0.001) {
			u *= 1.0 - smoothstep(0.05, 0.9, u_implode) * smoothstep(0.02, 0.5, r);
			u += vec3(0.8, 0.88, 1.0) * exp(-r * 18.0) * u_implode * 3.0;
		}
		col = mix(col, u, inside * u_uni_mix);
		col += mix(vec3(1.0, 0.8, 0.6), vec3(0.6, 0.78, 1.0), u_hue) * rim * 1.3 * u_uni_mix;
	}

	COLOR = vec4(col, fg_a * (1.0 - u_uni_mix));
}
