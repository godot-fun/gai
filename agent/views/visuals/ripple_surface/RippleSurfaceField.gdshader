shader_type canvas_item;
render_mode blend_disabled;

#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"
#include "res://agent/views/visuals/ripple_surface/RipplePlane.gdshaderinc"

// RG hold the heights of the long swell and the finer trailing ripples.
// BA hold their velocities in cells of travel, independent of frame time.
uniform int steps;
uniform float travel;
uniform float retention;

// Nine-point Laplacian. The diagonals keep circular fronts from turning
// into diamonds. The same stencil diffuses short-lived grid noise.
vec4 laplacian(vec2 p, vec4 center) {
	vec4 axes = state_offset(p, vec2(1.0, 0.0)) + state_offset(p, vec2(-1.0, 0.0))
		+ state_offset(p, vec2(0.0, 1.0)) + state_offset(p, vec2(0.0, -1.0));
	vec4 corners = state_offset(p, vec2(1.0, 1.0)) + state_offset(p, vec2(-1.0, 1.0))
		+ state_offset(p, vec2(1.0, -1.0)) + state_offset(p, vec2(-1.0, -1.0));
	return (4.0 * axes + corners - 20.0 * center) / 6.0;
}

void fragment() {
	if (reset) {
		COLOR = vec4(0.0);
	} else if (pass_kind >= steps) {
		COLOR = state_at(UV);
	} else {
		vec4 s = state_at(UV);
		vec4 lap = laplacian(UV, s);
		vec2 step_size = WAVE_SPEEDS * travel;
		vec2 velocity = s.ba + (lap.rg + 0.024 * lap.ba) * step_size;
		vec2 height = s.rg + velocity * step_size;
		for (int i = 0; i < impulse_count; i++) {
			vec4 hit = impulse_shapes[i];
			vec2 radius = max(hit.z * vec2(1.0, 0.54), vec2(2.5 * texel.y));
			vec2 d = (UV - pool_uv(hit.xy)) * vec2(aspect, 1.0);
			vec2 q = dot(d, d) / (radius * radius);
			// The displaced water rises around the hollow. Each profile
			// has zero integral, so a long run doesn't fill the pool.
			vec2 pressure = (1.0 - q) * exp(-q) * hit.w * vec2(1.0, 0.36);
			height += pressure;
			velocity += pressure * (1.15 * texel.y / radius);
		}
		vec2 edge = min(UV, 1.0 - UV) * vec2(aspect, 1.0);
		float bank = 1.0 - smoothstep(0.0, 0.065, min(edge.x, edge.y));
		vec2 decay = retention * (1.0 - travel * (vec2(0.0, 0.004) + 0.036 * bank));
		COLOR = vec4(height * decay, velocity * decay);
	}
}
