shader_type canvas_item;
render_mode blend_disabled;

#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

// RG = velocity in short sides per second, B = pressure, A = fresh dye.
// Dye is transferred once, on the next frame, before this grid advances.
uniform float dt;
uniform float spacing;

vec2 turn(vec2 v) {
	return vec2(-v.y, v.x);
}

vec2 flow(vec2 uv, vec2 scale) {
	vec2 mid = uv - 0.5 * dt * state_at(uv).rg / scale;
	return state_at(uv - dt * state_at(mid).rg / scale).rg;
}

vec2 vortex(vec2 p) {
	return 2.0 * turn(p) * exp(-dot(p, p));
}

// A broad eddy bends the plume, with smaller opposing curls breaking
// its outline. The brush carries less pigment between the wet ridges.
vec3 brush(vec2 p, vec4 payload, float amount) {
	float r2 = dot(p, p);
	if (r2 > 6.25) {
		return vec3(0.0);
	}
	float t = payload.w;
	// Rotated gradient of a Gaussian dipole. The return current
	// wraps around either side without crushing the ink at the front.
	vec2 tangent = turn(p);
	vec2 v = payload.xy + 2.0 * tangent * (payload.z - dot(tangent, payload.xy));
	vec2 axis = payload.xy / max(length(payload.xy), 0.0001);
	float x = dot(p, axis);
	float y = dot(p, turn(axis));
	float tendril = y + 0.21 * sin(3.2 * x + t) + 0.05 * sin(8.0 * x + 2.1 * t);
	float f = 0.54 + 0.33 * cos(tendril * 42.0 + x * 4.0) + 0.12 * cos(tendril * 78.0 - x * 3.0);
	float ink = exp(-1.15 * x * x - 8.0 * tendril * tendril) * f;
	float falloff = exp(-r2);
	v *= falloff;
	v += 0.15 * vortex((p + 0.64 * axis) * 2.8);
	v -= 0.18 * vortex((p - 0.68 * axis - 0.12 * turn(axis)) * 3.5);
	vec2 q = vec2(x, y);
	vec2 shear = vec2(sin(q.y * 17.0 + t), cos(q.x * 15.0 - t)) + 0.5 * sin(q.yx * 34.0 - t);
	v += 0.036 * falloff * (axis * shear.x + turn(axis) * shear.y);
	return vec3(v, amount * ink);
}

void fragment() {
	vec4 s = state_at(UV);
	if (reset) {
		COLOR = vec4(0.0);
	} else if (pass_kind == 0) {
		vec2 scale = vec2(aspect, 1.0) / min(aspect, 1.0);
		vec2 v = flow(UV, scale) * exp(-0.46 * dt);
		vec2 p0 = UV * scale;
		v += dt * (0.072 * sin(p0.yx * vec2(17.0, 14.0) + field_time * vec2(1.4, -1.1))
			+ 0.033 * sin(p0.yx * vec2(53.0, 42.0) - field_time * 1.8));
		float ink = 0.0;
		for (int i = 0; i < impulse_count; i++) {
			vec4 shape = impulse_shapes[i];
			vec2 p = (UV - shape.xy) * scale / shape.z;
			vec3 stroke = brush(p, impulse_vectors[i], shape.w);
			v += stroke.xy;
			ink += stroke.z;
		}
		vec2 edge = min(UV, 1.0 - UV) * scale;
		v *= smoothstep(vec2(0.0), vec2(0.038), edge);
		COLOR = vec4(v / max(1.0, length(v) / 0.64), s.b * 0.45, ink);
	} else if (pass_kind == 1) {
		vec4 l = state_offset(UV, vec2(-spacing, 0.0));
		vec4 r = state_offset(UV, vec2(spacing, 0.0));
		vec4 u = state_offset(UV, vec2(0.0, -spacing));
		vec4 d = state_offset(UV, vec2(0.0, spacing));
		float divergence = 0.5 * spacing * (r.r - l.r + d.g - u.g);
		COLOR = vec4(s.rg, (l.b + r.b + u.b + d.b - divergence) * 0.25, s.a);
	} else {
		float l = state_offset(UV, vec2(-1.0, 0.0)).b;
		float r = state_offset(UV, vec2(1.0, 0.0)).b;
		float u = state_offset(UV, vec2(0.0, -1.0)).b;
		float d = state_offset(UV, vec2(0.0, 1.0)).b;
		COLOR = vec4(s.rg - 0.5 * vec2(r - l, d - u), s.ba);
	}
}
