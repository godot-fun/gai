shader_type canvas_item;
render_mode blend_disabled;

#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

uniform sampler2D flow_tex : repeat_disable, filter_linear;
uniform float dt;

// Deposit the two pigments separately so crossing filaments remain
// visible. B carries mineral pigment and A holds the signed ink still
// dissolving into the moving water.
vec4 deposit(vec4 old, float ink) {
	float wet = old.a + ink;
	float release = 1.0 - exp(-dt * 10.0);
	float band = (abs(wet) - 0.28) * 24.0;
	float mineral = exp(-band * band) * abs(ink);
	vec3 fresh = vec3(max(wet, 0.0) * release, max(-wet, 0.0) * release, mineral);
	return vec4(old.rgb + fresh * (1.0 - old.rgb), wet * (1.0 - release));
}

// Catmull-Rom interpolation. Combine the positive middle weights on
// each axis into a linear fetch to keep thin strands at nine samples.
vec4 carry(vec2 uv) {
	vec2 cell = uv / texel - 0.5;
	vec2 f = fract(cell);
	vec2 start = (floor(cell) + 0.5) * texel;
	vec2 a = -0.5 * f * (1.0 - f) * (1.0 - f);
	vec2 c = -0.5 * f * f * (1.0 - f);
	vec2 b = 1.0 - a - c;
	vec2 mid = start + texel * (f * (0.5 + f * (2.0 - 1.5 * f))) / b;
	vec2 lo = start - texel;
	vec2 hi = start + 2.0 * texel;
	vec4 top = a.x * state_at(lo) + b.x * state_at(vec2(mid.x, lo.y)) + c.x * state_at(vec2(hi.x, lo.y));
	vec4 row = a.x * state_at(vec2(lo.x, mid.y)) + b.x * state_at(mid) + c.x * state_at(vec2(hi.x, mid.y));
	vec4 bottom = a.x * state_at(vec2(lo.x, hi.y)) + b.x * state_at(vec2(mid.x, hi.y)) + c.x * state_at(hi);
	return clamp(a.y * top + b.y * row + c.y * bottom, vec4(0.0, 0.0, 0.0, -1.0), vec4(1.0));
}

void fragment() {
	if (reset) {
		COLOR = vec4(0.0);
	} else if (pass_kind == 0) {
		COLOR = deposit(state_at(UV), texture(flow_tex, UV).a);
	} else {
		vec2 step_uv = dt * min(aspect, 1.0) / vec2(aspect, 1.0);
		vec2 mid = UV - 0.5 * step_uv * texture(flow_tex, UV).rg;
		vec2 origin = UV - step_uv * texture(flow_tex, mid).rg;
		COLOR = carry(origin) * exp(-dt * vec4(0.29, 0.29, 0.46, 0.0));
	}
}
