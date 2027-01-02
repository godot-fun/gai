shader_type canvas_item;
render_mode blend_disabled;

// Gray-Scott in petal coordinates. R = substrate, G = catalyst. The blue
// channel lags behind the fronts so new growth can catch the light.
#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

uniform vec2 regime;
uniform float growth;

// Each bilinear fetch contains one corner, two axial neighbors and the
// center. At 1/3 cell the four taps give the 0.05/0.20/-1 stencil exactly.
vec2 laplacian(vec2 uv, vec2 center) {
	vec2 d = texel / 3.0;
	vec2 sum = texture(state_tex, uv + d).rg + texture(state_tex, uv - d).rg;
	d.x = -d.x;
	sum += texture(state_tex, uv + d).rg + texture(state_tex, uv - d).rg;
	return 0.45 * sum - 1.8 * center;
}

void fragment() {
	if (reset) {
		// Start with broken, offset colonies across the entire sheet so the
		// smallest bud has living tissue as soon as its petals unfold.
		vec2 point = UV * 17.0;
		vec2 tile = floor(point);
		vec2 offset = vec2(field_hash(tile), field_hash(tile + 31.7));
		vec2 p = fract(point) - (offset * 0.55 + 0.225);
		float b = (1.0 - smoothstep(0.105, 0.28, length(p))) * (0.43 + 0.2 * field_hash(tile + 9.3));
		COLOR = vec4(1.0 - b, b, b, 1.0);
	} else {
		vec3 s = state_at(UV).rgb;
		// A slow nutrient gradient passes through the sheet. Without it a
		// mature maze can lock into equilibrium during a long tool call.
		float supply = 0.61 * sin(dot(UV, vec2(9.0, 4.7)) + 0.58 * field_time)
			+ 0.39 * sin(dot(UV, vec2(-6.0, 13.0)) - 0.74 * field_time);
		vec2 rates = regime + vec2(-0.0034, 0.0042) * supply;
		float reaction = s.r * s.g * s.g;
		vec2 speed = laplacian(UV, s.rg) * vec2(1.0, 0.5);
		speed += vec2(rates.x * (1.0 - s.r) - reaction, reaction - (rates.x + rates.y) * s.g);
		vec2 next = s.rg + speed * growth;
		for (int i = 0; i < impulse_count; i++) {
			float seed = 0.55 * impulse_shapes[i].w * impulse_falloff(UV, impulse_shapes[i]);
			next = vec2(min(next.x, 1.0 - seed), max(next.y, seed));
		}
		COLOR = vec4(clamp(next, vec2(0.0), vec2(1.0)), mix(s.b, s.g, growth * 0.014), 1.0);
	}
}
