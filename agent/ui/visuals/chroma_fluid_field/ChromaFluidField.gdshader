shader_type canvas_item;

// The field is drawn only as line segments: one per grid point, from the point along its own
// velocity. The velocity is fetched in the vertex stage, so the grid costs one texture read per
// point instead of a fullscreen per-pixel search; COLOR.r arrives from the mesh as the line
// corner (0 at the point, 1 at the tip). Like the source shaders, the fragment stage samples the
// field again under itself, so a line shifts hue along its length as the flow changes.
uniform sampler2D field_tex : filter_linear, repeat_disable;
uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float vector_scale = 2.5;
uniform float activity : hint_range(0.0, 1.0) = 0.0;
uniform float field_time = 0.0;
uniform float rest_level = 0.35;
uniform float palette_gain = 1.25;
uniform float line_alpha = 0.9;
uniform float failure_tint : hint_range(0.0, 1.0) = 0.0;
uniform vec4 error_color : source_color = vec4(1.0, 0.35, 0.35, 1.0);

void vertex() {
	vec2 point = UV * screen_size;
	VERTEX = point + (COLOR.r * 2.0 - 1.0) * texture(field_tex, UV).xy * vector_scale;
}

void fragment() {
	vec2 velocity = texture(field_tex, SCREEN_UV).xy;
	float energy = clamp(length(velocity) / 6.0, 0.0, 1.0);
	float heading = atan(velocity.y, velocity.x) / 6.28318;
	float palette_t = heading + field_time * 0.06 + energy * 0.25;
	// Inigo Quilez cosine palette — https://iquilezles.org/articles/palettes/
	vec3 rainbow = clamp(vec3(0.56) + vec3(0.44) * cos(6.28318 * (palette_t + vec3(0.0, 0.33, 0.67))), 0.0, 1.0);
	vec3 color = mix(vec3(rest_level), rainbow * palette_gain, smoothstep(0.0, 1.0, energy));
	color = mix(color, error_color.rgb, failure_tint * 0.7);
	// Resting grid points stay a quiet grey; a moving line takes the full stroke alpha.
	float presence = mix(0.75, 1.0, smoothstep(0.0, 0.3, energy));
	COLOR = vec4(color, line_alpha * presence * smoothstep(0.0, 0.08, activity));
}
