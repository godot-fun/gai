shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

// Only the opaque 3D instrument writes into this buffer. Use its actual
// relief for contact shadows, including the gaps between individual teeth.
uniform sampler2D surface : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 clip_planes;
uniform float strength;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv) {
	float z = textureLod(surface, uv, 0.0).r;
	return clip_planes.x * clip_planes.y / mix(clip_planes.x, clip_planes.y, z);
}

void fragment() {
	float z = linear_depth(SCREEN_UV);
	if (z > clip_planes.y - 0.01 || strength < 0.001) { discard; }
	// World length to UV. Use the camera's off-axis projection so the
	// penumbra stays fixed on a bezel through the macro and pullback.
	float scale = 0.5 * PROJECTION_MATRIX[1][1] / z;
	vec2 key = vec2(-0.596, -0.803);
	float occluded = 0.0;
	float cast = 0.0;
	for (int i = 0; i < 24; i++) {
		float u = (float(i) + 0.5) / 24.0;
		float a = float(i) * 2.399963;
		float radius = 0.018 + 0.35 * u * u;
		vec2 dir = vec2(cos(a), sin(a));
		float delta = z - linear_depth(SCREEN_UV + dir * radius * scale);
		float slope = smoothstep(0.16 * radius, 0.81 * radius + 0.012, delta);
		occluded += slope * (1.0 - smoothstep(0.28, 0.865, delta));
		float s = 0.024 + 0.753 * u * u;
		vec2 ray = s * (key + 0.116 * dir);
		float block = z - linear_depth(SCREEN_UV + ray * scale);
		float rise = smoothstep(0.579 * s, 0.928 * s + 0.029, block);
		cast += rise * (1.0 - smoothstep(0.97, 1.974, block));
	}
	float shade = 1.0 - exp(-(1.25 * occluded + 1.72 * cast) / 24.0);
	ALBEDO = vec3(0.008, 0.013, 0.031);
	ALPHA = 0.92 * shade * strength;
}
