shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D agent_tex : repeat_disable, filter_nearest;
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform float field_time = 0.0;
uniform vec4 slow_color : source_color = vec4(0.12, 0.24, 0.4, 1.0);
uniform vec4 middle_color : source_color = vec4(0.0, 0.85, 0.75, 1.0);
uniform vec4 fast_color : source_color = vec4(1.0, 0.94, 0.6, 1.0);
varying float particle_speed;
varying vec4 particle_color;

void vertex() {
	int x = INSTANCE_ID % 64;
	int y = INSTANCE_ID / 64;
	vec4 state = texelFetch(agent_tex, ivec2(x, y), 0);
	vec2 velocity_px = state.zw * viewport_size;
	particle_speed = clamp(length(velocity_px) / 600.0, 0.0, 1.0);
	particle_color = particle_speed < 0.65 ? mix(slow_color, middle_color, particle_speed / 0.65) : mix(middle_color, fast_color, (particle_speed - 0.65) / 0.35);
	float heading = atan(velocity_px.y, velocity_px.x);
	float stretch = mix(1.0, 3.2, particle_speed);
	mat2 rotation = mat2(vec2(cos(heading), sin(heading)), vec2(-sin(heading), cos(heading)));
	VERTEX = rotation * (VERTEX * vec2(stretch, 1.0)) + state.xy * viewport_size;
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float radius = length(point);
	float core = 1.0 - smoothstep(0.38, 0.72, radius);
	float glow = (1.0 - smoothstep(0.32, 1.0, radius)) * mix(0.16, 0.42, particle_speed);
	// The light-theme ink pass spends the additive brightness as alpha so dark ink remains
	// legible over white without adding a full-rect veil.
	float alpha = min(mix(0.46, 0.92, particle_speed) * (core + glow) * 1.45 * (1.0 - smoothstep(0.88, 1.0, radius)), 1.0);
	COLOR = vec4(particle_color.rgb, alpha);
}
