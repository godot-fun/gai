shader_type canvas_item;

// Repeatedly remaps the live application into a moving perspective portal. Each level uses a
// different phase, hue, shear and chromatic delay, so the stack reads as parallel moments of the
// same interface rather than copies of one static texture.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 accent_color : source_color = vec4(0.28, 0.72, 1.0, 1.0);
uniform float recursion_depth : hint_range(0.0, 7.0) = 0.0;
uniform float depth_velocity = 0.0;
uniform float event_energy : hint_range(0.0, 1.0) = 0.0;
uniform float collapse_wave : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;
uniform float direction = 1.0;

const int MAX_LAYERS = 7;

mat2 rotate_2d(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, -s), vec2(s, c));
}

float box_edge(vec2 point, vec2 half_size) {
	vec2 distance = abs(point) - half_size;
	return max(distance.x, distance.y);
}

vec3 layer_palette(float layer) {
	vec3 shifted = 0.54 + 0.46 * cos(vec3(0.0, 2.1, 4.2) + layer * 1.19 + phase * 0.17 * direction);
	return mix(accent_color.rgb, shifted, 0.34);
}

void fragment() {
	vec2 source_uv = SCREEN_UV;
	vec2 local = SCREEN_UV - vec2(0.5);
	vec3 rim_light = vec3(0.0);
	float shadow = 0.0;
	float entered_layers = 0.0;
	float active = 1.0;

	for (int index = 0; index < MAX_LAYERS; index++) {
		float layer = float(index);
		float available = clamp(recursion_depth - layer, 0.0, 1.0) * active;
		float layer_phase = phase * (0.62 + layer * 0.115) + layer * 2.399 + direction * layer * 0.37;
		float scale = 0.615 - layer * 0.012;
		vec2 drift = vec2(cos(layer_phase * 0.73), sin(layer_phase * 0.91)) * (0.010 + event_energy * 0.008);
		float perspective = 1.0 + local.y * (0.10 + 0.025 * sin(layer_phase));
		vec2 portal = local - drift;
		portal.x /= perspective;
		portal = rotate_2d((0.010 + layer * 0.004) * sin(layer_phase) * direction) * portal;
		vec2 child = portal / scale;
		float edge_distance = box_edge(child, vec2(0.5));
		float feather = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) * (5.0 + layer * 1.5) / scale;
		float inside = 1.0 - smoothstep(-feather, feather, edge_distance);
		float enter = available * inside;

		float rim = (1.0 - smoothstep(feather * 0.35, feather * 3.2, abs(edge_distance))) * available;
		float outer_shadow = (1.0 - smoothstep(0.0, feather * 8.0, max(edge_distance, 0.0))) * (1.0 - inside) * available;
		vec3 palette = layer_palette(layer);
		rim_light += palette * rim * (0.13 + event_energy * 0.48) * active;
		shadow += outer_shadow * (0.10 + layer * 0.018) * active;

		// Independent movement gives each nested copy a different apparent clock rate.
		vec2 time_slip = vec2(sin(layer_phase * 1.31), cos(layer_phase * 0.87)) * SCREEN_PIXEL_SIZE * (2.0 + layer * 1.7) * event_energy;
		source_uv = mix(source_uv, clamp(child + vec2(0.5) + time_slip, vec2(0.0), vec2(1.0)), enter);
		local = child;
		entered_layers += enter;
		active *= inside * step(layer + 0.001, recursion_depth);
	}

	float normalized_depth = entered_layers / float(MAX_LAYERS);
	vec2 radial = SCREEN_UV - vec2(0.5);
	float chroma_strength = (event_energy * 1.7 + abs(depth_velocity) * 0.75 + collapse_wave * 2.4) * normalized_depth;
	vec2 chroma = normalize(radial + vec2(0.0001)) * SCREEN_PIXEL_SIZE * (2.0 + entered_layers * 1.6) * chroma_strength;
	float mip = clamp(entered_layers * 0.20 + abs(depth_velocity) * 0.45, 0.0, 2.5);
	vec3 nested;
	nested.r = textureLod(screen_texture, clamp(source_uv + chroma, vec2(0.0), vec2(1.0)), mip).r;
	nested.g = textureLod(screen_texture, source_uv, mip * 0.45).g;
	nested.b = textureLod(screen_texture, clamp(source_uv - chroma, vec2(0.0), vec2(1.0)), mip).b;

	// Completion races out from the deepest doorway and compresses all layers into one caustic.
	float radius = length(radial * vec2(1.0, 1.72));
	float wave_position = (1.0 - collapse_wave) * 0.82;
	float wave = exp(-pow((radius - wave_position) * 28.0, 2.0)) * step(0.001, collapse_wave);
	vec3 source = texture(screen_texture, SCREEN_UV).rgb;
	float tint_amount = clamp(normalized_depth * (0.13 + event_energy * 0.13), 0.0, 0.28);
	nested = mix(nested, nested * layer_palette(floor(entered_layers)), tint_amount);
	nested *= 1.0 - clamp(shadow, 0.0, 0.42);
	nested += rim_light + layer_palette(entered_layers) * wave * (0.18 + collapse_wave * 0.48);

	float visible_amount = smoothstep(0.0, 0.06, recursion_depth);
	vec3 result = mix(source, nested, visible_amount);
	COLOR = vec4(result, 1.0);
}
