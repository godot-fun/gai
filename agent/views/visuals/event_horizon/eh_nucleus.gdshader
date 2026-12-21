// The last dense remnant. Project a curved strip along the orbit so even
// the nose and the thin trailing shock wrap around the shadow together.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_capture.gdshaderinc"

varying vec2 core_uv;
varying vec3 state;

void vertex() {
	vec4 orbit = u_fall[0];
	float age = orbit.x;
	float sink = smoothstep(0.86, 1.08, age);
	float head = age - 0.023;
	float phase = head + (UV.x - 0.84) * mix(0.179, 0.053, sink);
	vec2 p = fall_point(orbit, phase);
	vec2 dp = fall_point(orbit, phase + 0.001) - p;
	vec2 side = normalize(vec2(-dp.y, dp.x) + vec2(1e-7));
	float width = orbit.z * mix(0.29, 0.11, smoothstep(0.72, 1.16, age));
	core_uv = vec2((UV.x - 0.84) * 10.0, (UV.y - 0.5) * 6.6);
	VERTEX = u_center + (p + side * width * core_uv.y) * u_shadow;
	state = vec3(age, phase, orbit.w);
}

void fragment() {
	vec2 q = core_uv;
	float radius = length(FRAGCOORD.xy - u_center) / u_shadow;
	float age = state.x;
	float shift = 1.0 - smoothstep(0.63, 1.02, radius);
	float heat = smoothstep(0.50, 0.99, age);
	vec2 flow = vec2(0.073 * q.x + age * 2.67, q.y * 0.18 + state.z);
	vec3 noise = textureLod(noise_tex, flow, 1.8).rgb;
	vec3 ash = textureLod(noise_tex, flow * 2.8 + noise.gb * 0.28, 1.4).rgb;
	float wake = smoothstep(0.0, 2.1, -q.x);
	float dust = smoothstep(0.53, 0.82, ash.g + 0.27 * noise.g);
	q.y += wake * (0.54 * sin(q.x * 1.77 + 17.0 * age) + 0.48 * (noise.g - 0.41));
	float d = length(vec2(q.x, q.y * (1.0 + q.x * 0.09)));
	d += (0.41 * noise.g + 0.29 * ash.g - 0.25) * (1.0 - shift);
	float density = 1.0 - smoothstep(0.73, 1.01, d);
	float edge = exp(-abs(d - 0.83) * 6.4);
	float sun = smoothstep(-0.71, 0.81, q.x + 0.35 * (noise.r - 0.5));
	float shell = edge * (0.15 + 2.1 * sun + 0.5 * ash.r);
	float interior = density * (0.02 + 1.8 * ash.g * ash.g) * (0.16 + 1.38 * sun * sun);
	float arc = exp(-abs(abs(q.y) - 0.82 - 0.34 * (noise.r - 0.5)) * 4.3);
	float trail = (arc + 0.42 * exp(-q.y * q.y * 0.85)) * (0.19 + 2.34 * noise.g * ash.r);
	trail *= smoothstep(0.1, 0.88, -q.x) * smoothstep(-8.3, -1.0, q.x);
	float energy = (shell + interior + trail) * (0.79 + 2.2 * heat);
	energy += exp(-d * 2.1) * heat * 1.7;
	vec3 fire = fire_color(state.z, 0.21 + 0.28 * heat);
	// Cool the trailing gas first. The dense inner knot outshines its
	// stripped wake before redshifting through the last fraction of a turn.
	float skin = exp(-d * d * 3.8);
	energy += 1.96 * heat * skin;
	float scatter = wake * exp(-q.y * q.y * 0.5) * smoothstep(-8.3, -2.0, q.x);
	energy += (0.05 + 2.4 * dust * dust) * scatter;
	energy *= 1.0 - 0.78 * shift * wake;
	vec3 col = fire * energy + vec3(0.96, 0.78, 0.41) * max(0.0, energy - 2.6);
	vec3 ember = vec3(1.0, 0.058, 0.003) * energy * (0.47 + 0.71 * ash.g);
	ember += vec3(1.0, 0.33, 0.065) * (edge + skin * 2.8) * (0.94 + 0.73 * ash.r);
	col = mix(col, ember, smoothstep(0.0, 0.59, shift));
	vec4 bh = texture(bh_tex, FRAGCOORD.xy / u_size);
	float behind = step(state.z, 0.0) * (1.0 - smoothstep(0.47, 0.8, state.y));
	float gate = smoothstep(0.43, 0.65, age) * (1.0 - smoothstep(1.15, 1.285, age));
	gate *= lane_visibility(bh.rgb, radius) * (1.0 - behind * bh.a);
	gate *= smoothstep(0.56, 0.755, radius) * (1.0 - smoothstep(1.12, 1.60, q.x));
	COLOR = vec4(col, min(1.0, density + 0.91 * trail)) * (gate * u_gain);
}
