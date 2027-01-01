shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"

varying flat vec3 tint;
varying flat vec4 shard;
varying flat vec3 polish;
varying vec2 point;

// One static batch. A particle's path, angular momentum and spin are all
// derived from its id, so there is no simulation to reset on a resize.
vec4 noise4(float id) {
	vec4 v = fract((id + 1.0) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	v += dot(v, v.wzxy + 33.33);
	return fract((v.xxyz + v.yzzw) * v.zywx);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec4 h = noise4(id);
	vec4 k = noise4(id + 431.0);
	bool stone = id < 98.0;
	bool broad = id < 19.0;
	float speed = (stone ? 0.073 : 0.126) * (0.64 + 0.97 * h.y);
	float t = fract(k.x + phase * speed);
	float r = (1.0 - t) * (3.62 - 0.92 * t);
	float offset = (k.z - 0.5) * (0.13 + 0.91 * h.w * h.w);
	float arc = orbit_angle(r) + offset + step(0.5, h.x) * PI;
	bool drifting = k.y > 0.50 || broad;
	if (drifting) {
		arc = h.x * TAU + t * (2.62 + k.y * 1.6) + phase * 0.057 + 1.76 * sq(motion.w);
	}
	float alpha = smoothstep(0.0, 0.26, t) * (1.0 - smoothstep(0.64, 0.99, t));
	float twinkle = 0.5 + 0.5 * sin(phase * (1.8 + 1.4 * k.w) + 40.0 * h.w);
	float pulse = wave.y * exp2(-9.0 * sq(t - wave.x));

	// Project the tangent of a contracting spiral, then tumble the
	// individual mirror about its two local axes.
	vec2 radial = vec2(cos(arc), sin(arc));
	vec2 tangent = vec2(-radial.y, radial.x);
	mat2 bank = orbit_bank();
	vec2 span = orbit_span();
	span.y += (h.y - 0.5) * (drifting ? 0.35 : 0.047);
	vec2 axis = normalize((tangent * (drifting ? r : 1.48) - radial) * span);
	vec2 center = bank * (radial * r * span);
	float scale = radius * (0.53 + 0.32 * r);
	vec2 uv = UV * 2.0 - 1.0;
	tint = spectrum(arc, 2.4 * h.z);
	shard = vec4(float(stone), alpha, h.z, k.y);
	if (stone) {
		float spin = k.z * TAU + phase * (0.26 + 0.68 * k.w);
		float yaw = h.x * TAU + phase * (0.15 + 0.37 * h.w);
		float sz = scale * (broad ? 0.14 + 0.225 * h.z : 0.021 + 0.114 * h.z * h.z);
		float width = 0.16 + 0.46 * k.y;
		float sn = sin(spin);
		float cs = cos(spin);
		float sy = sin(yaw);
		float cy = cos(yaw);
		vec3 u = vec3(cy, 0.0, sy);
		vec3 v = vec3(-sy * sn, cs, cy * sn);
		vec3 normal = cross(u, v);
		float key = dot(normal, normalize(vec3(-0.6, 0.44, 0.72)));
		float spec = pow(abs(key), 14.0);
		polish = vec3(0.5 + 0.5 * key, spec, sn);
		vec3 local = sz * (u * uv.x + v * uv.y * width);
		mat2 turn = mat2(axis, vec2(-axis.y, axis.x));
		point = focus + radius * center + bank * turn * local.xy / (1.0 + local.z / max(1.0, radius * 3.0));
		shard.y *= (0.60 + 0.39 * twinkle + pulse * 0.24) * smoothstep(0.0, 0.12, abs(normal.z));
	} else {
		float length_px = (1.7 + 3.8 * h.z * h.z) * clamp(scale * 0.004, 0.66, 2.3);
		float streak = 1.0 + k.w * k.w * (0.62 + motion.x * 1.6 + pulse * 3.5 + 5.0 * motion.w);
		vec2 delta = axis * uv.x * streak + vec2(-axis.y, axis.x) * uv.y;
		point = focus + radius * center + length_px * bank * delta;
		polish = vec3(0.0);
		shard.y *= (0.18 + 0.68 * twinkle * twinkle + 0.34 * pulse);
	}
	shard.y *= smoothstep(5.0, 60.0, radius);
	VERTEX = point;
}

vec4 splinter(vec2 p, vec2 uv) {
	// Four cuts leave a sliver of the captured window on each chip.
	float a = max(p.y + (0.41 + 0.53 * shard.z) * p.x, -p.y - 0.4 * shard.w * p.x) - 0.52;
	float b = max(-p.x + (0.33 + 0.24 * shard.w) * p.y, p.x - (0.09 + 0.31 * shard.z) * p.y) - 0.71;
	float d = max(a, b);
	float px = max(fwidth(d), 0.001);
	float opacity = 1.0 - smoothstep(-px, 0.0, d);
	float rim = exp2(-1.8 * abs(d / px + 0.95));
	float cut = p.y + (0.31 + 0.55 * shard.z) * p.x - 0.19;
	float facet = smoothstep(-px, px, cut);
	vec2 tilt = vec2(shard.z - 0.5, polish.z) * 0.071;
	vec2 pos = clamp(uv + tilt * (facet - 0.47) + 0.055 * p, 0.0, 1.0);
	vec3 reflection = textureLod(ui, pos, 0.85).rgb;
	vec3 body = mix(reflection, tint, 0.12 + 0.27 * polish.x + 0.19 * facet);
	float fire = polish.y + rim * (0.56 + 0.62 * polish.x);
	fire += exp2(-2.4 * abs(cut) / px) * (0.12 + 0.28 * polish.y);
	float film = exp2(-31.0 * sq(p.x + 0.95 * p.y - 0.45 * polish.z));
	body += (night ? tint : tint * -0.52) * 0.49 * film * polish.x;
	body += (night ? mix(tint, vec3(1.0), 0.52) : tint * -0.45) * fire;
	return vec4(body, opacity * (0.66 + rim * 0.43 + 0.15 * facet));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 fragment_color;
	if (shard.x > 0.5) {
		fragment_color = splinter(p, SCREEN_UV);
	} else {
		float d = dot(p, p);
		float spark = exp2(-24.0 * d) + 0.14 * exp2(-5.5 * d);
		fragment_color = vec4(night ? mix(tint, vec3(1.0), 0.62) : tint, spark * (night ? 1.72 : 0.86));
	}
	float opacity = fragment_color.a * shard.y * COLOR.a;
	if (opacity < 0.006) {
		discard;
	}
	float mask = free_space(point, SCREEN_UV, protected_ui(SCREEN_UV));
	COLOR = vec4(fragment_color.rgb, min(1.0, opacity) * mask);
}
