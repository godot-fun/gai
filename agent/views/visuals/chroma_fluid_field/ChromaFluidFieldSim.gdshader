shader_type canvas_item;
render_mode blend_disabled;

// Navier–Stokes velocity field for Chroma Fluid Field, ported from the rgbjoy.com page background.
// One RGBA field carries everything: RG = velocity in screen pixels per frame, B = divergence,
// A = pressure (kept between frames as a warm start). Pass kinds below.
#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

const int PASS_ADVECT = 0;
const int PASS_WALL = 1;
const int PASS_DIVERGENCE = 2;
const int PASS_JACOBI = 3;
const int PASS_PROJECT = 4;
const int PASS_DAMPING = 5;

uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float touch_gain = 2.0;
uniform float velocity_limit = 30.0;
uniform float velocity_damping = 0.985;
uniform float velocity_sleep = 0.015;
uniform float jacobi_alpha = -1.0;
uniform float jacobi_beta = 0.25;

// Round-capped segment stamp: (1 - r²) inside the capsule, zero outside. Shape xy is the segment
// start and zw its end in screen UV; payload xy is the injected velocity and z the cap thickness.
// The source effect stamps gpu-io's 18-segment triangle fan, whose 1 - r² falloff fades to zero at
// both segment ends; a capsule distance keeps one clean brush across the whole stamp.
float capsule_falloff(vec2 uv, vec4 segment, float thickness) {
	vec2 point = uv * screen_size;
	vec2 start = segment.xy * screen_size;
	vec2 axis = segment.zw * screen_size - start;
	float along = clamp(dot(point - start, axis) / max(dot(axis, axis), 0.0001), 0.0, 1.0);
	float distance_px = length(point - (start + axis * along));
	float ratio = distance_px / max(thickness * 0.5, 0.5);
	return max(1.0 - ratio * ratio, 0.0);
}

void fragment() {
	vec4 state = state_at(UV);
	vec4 color = state;
	if (reset) {
		color = vec4(0.0);
	} else if (pass_kind == PASS_ADVECT) {
		vec4 carried = state_at(UV - state.rg / screen_size);
		vec2 velocity = carried.rg;
		for (int index = 0; index < impulse_count; index++) {
			vec4 segment = impulse_shapes[index];
			vec4 payload = impulse_vectors[index];
			velocity += payload.xy * capsule_falloff(UV, segment, payload.z) * touch_gain;
		}
		float magnitude = length(velocity);
		if (magnitude > velocity_limit) {
			velocity = velocity / magnitude * velocity_limit;
		}
		color = vec4(velocity, 0.0, state.a);
	} else if (pass_kind == PASS_WALL) {
		// Zero the velocity normal to the window edges so the field stays inside the interface.
		vec2 velocity = state.rg;
		if (UV.x < texel.x || UV.x > 1.0 - texel.x) {
			velocity.x = 0.0;
		}
		if (UV.y < texel.y || UV.y > 1.0 - texel.y) {
			velocity.y = 0.0;
		}
		color = vec4(velocity, state.ba);
	} else if (pass_kind == PASS_DIVERGENCE) {
		float north = state_offset(UV, vec2(0.0, 1.0)).g;
		float south = state_offset(UV, vec2(0.0, -1.0)).g;
		float east = state_offset(UV, vec2(1.0, 0.0)).r;
		float west = state_offset(UV, vec2(-1.0, 0.0)).r;
		color = vec4(state.rg, 0.5 * (east - west + north - south), state.a);
	} else if (pass_kind == PASS_JACOBI) {
		float north = state_offset(UV, vec2(0.0, 1.0)).a;
		float south = state_offset(UV, vec2(0.0, -1.0)).a;
		float east = state_offset(UV, vec2(1.0, 0.0)).a;
		float west = state_offset(UV, vec2(-1.0, 0.0)).a;
		float pressure = (north + south + east + west + jacobi_alpha * state.b) * jacobi_beta;
		color = vec4(state.rg, state.b, pressure);
	} else if (pass_kind == PASS_PROJECT) {
		float north = state_offset(UV, vec2(0.0, 1.0)).a;
		float south = state_offset(UV, vec2(0.0, -1.0)).a;
		float east = state_offset(UV, vec2(1.0, 0.0)).a;
		float west = state_offset(UV, vec2(-1.0, 0.0)).a;
		color = vec4(state.rg - 0.5 * vec2(east - west, north - south), state.b, state.a);
	} else if (pass_kind == PASS_DAMPING) {
		// Damp the whole field every step and snap slow cells to rest so it fully settles.
		vec2 velocity = state.rg * velocity_damping;
		if (length(velocity) < velocity_sleep) {
			velocity = vec2(0.0);
		}
		color = vec4(velocity, state.ba);
	}
	COLOR = color;
}
