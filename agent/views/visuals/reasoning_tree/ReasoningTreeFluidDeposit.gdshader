shader_type canvas_item;
render_mode blend_add;

uniform sampler2D agent_tex : repeat_disable, filter_nearest;
varying float active_particle;

void vertex() {
	float index = floor(UV.y * 64.0) * 64.0 + floor(UV.x * 64.0);
	active_particle = 1.0 - step(3500.0, index);
	VERTEX = textureLod(agent_tex, UV, 0.0).xy;
}

void fragment() {
	COLOR = vec4(active_particle, 0.0, 0.0, active_particle);
}
