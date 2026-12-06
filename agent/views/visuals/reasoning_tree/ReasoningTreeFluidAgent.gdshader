shader_type canvas_item;
render_mode blend_disabled;

#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

const int PASS_UPDATE = 0;
uniform sampler2D density_tex : repeat_disable, filter_linear;
uniform vec2 density_texel = vec2(0.004);
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform vec2 pointer = vec2(-1.0);
uniform float pointer_mode = -1.0;
uniform float toolbar_uv = 0.05;
uniform float step_delta = 0.016;
uniform float turbulence = 0.0;
uniform vec4 burst = vec4(0.0);

void fragment() {
	vec4 state = state_at(UV);
	if (pass_kind != PASS_UPDATE) {
		COLOR = state;
	} else {
		vec2 seed = UV * vec2(311.7, 127.1);
		if (reset) {
			vec2 position = vec2(field_hash(seed + 1.3), mix(toolbar_uv, 1.0, field_hash(seed + 4.7)));
			float angle = field_hash(seed + 8.1) * TAU;
			vec2 velocity_px = vec2(cos(angle), sin(angle)) * mix(15.0, 65.0, field_hash(seed + 9.4));
			COLOR = vec4(position, velocity_px / viewport_size);
		} else {
			vec2 position = state.xy;
			vec2 velocity_px = state.zw * viewport_size;
			float left = texture(density_tex, position - vec2(density_texel.x, 0.0)).r;
			float right = texture(density_tex, position + vec2(density_texel.x, 0.0)).r;
			float up = texture(density_tex, position - vec2(0.0, density_texel.y)).r;
			float down = texture(density_tex, position + vec2(0.0, density_texel.y)).r;
			vec2 density_force = -vec2(right - left, down - up) * 460.0;
			velocity_px += density_force * step_delta;
			if (pointer_mode >= 0.0) {
				vec2 offset_px = (position - pointer) * viewport_size;
				float distance_px = max(length(offset_px), 1.0);
				vec2 direction = offset_px / distance_px;
				if (pointer_mode > 0.5) {
					velocity_px -= direction * min(6500000.0 / (distance_px * distance_px), 1900.0) * step_delta;
				} else if (distance_px < 200.0) {
					float proximity = 1.0 - distance_px / 200.0;
					proximity = proximity * proximity * (3.0 - 2.0 * proximity);
					velocity_px += direction * proximity * 7200.0 * step_delta;
				}
			}
			float noise_angle = field_hash(seed + floor(field_time * 30.0)) * TAU;
			velocity_px += vec2(cos(noise_angle), sin(noise_angle)) * turbulence * 180.0 * step_delta;
			if (burst.w > 0.5) {
				vec2 burst_offset = (position - burst.xy) * viewport_size;
				float burst_distance = length(burst_offset);
				if (burst_distance < 200.0 && burst_distance > 0.1) {
					velocity_px += normalize(burst_offset).yx * vec2(-1.0, 1.0) * burst.z * (1.0 - burst_distance / 200.0) * 460.0;
				}
			}
			velocity_px *= pow(0.96, step_delta * 60.0);
			float speed = length(velocity_px);
			if (speed > 900.0) velocity_px *= 900.0 / speed;
			position += velocity_px / viewport_size * step_delta;
			if (position.x < 0.0 || position.x > 1.0) velocity_px.x *= -1.0;
			if (position.y < toolbar_uv || position.y > 1.0) velocity_px.y *= -1.0;
			position = clamp(position, vec2(0.0, toolbar_uv), vec2(1.0));
			COLOR = vec4(position, velocity_px / viewport_size);
		}
	}
}
