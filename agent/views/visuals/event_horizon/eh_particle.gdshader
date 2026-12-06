// Glowing matter stripped off the page: one velocity-aligned streak per particle.
// Geometry is a CPU-batched triangle array in screen space (like the shards), so the
// lensing and redshift are already applied when the vertices are written.
shader_type canvas_item;
render_mode blend_add, unshaded;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	// Spark profile: soft bright head, tapering tail — no symmetric capsule.
	vec2 q = UV * 2.0 - 1.0;
	float across = exp(-q.y * q.y * 3.4);
	float along = smoothstep(-1.0, 0.85, q.x);
	float head = exp(-pow((q.x - 0.5) * 1.8, 2.0));
	float core = exp(-q.y * q.y * 14.0) * head;
	float shape = across * along * (0.28 + 1.15 * head) + core * 0.75;
	COLOR = vec4(v_color.rgb * shape * v_color.a, 1.0);
}
