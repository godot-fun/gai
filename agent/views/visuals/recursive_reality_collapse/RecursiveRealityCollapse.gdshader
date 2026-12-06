shader_type canvas_item;

// A live recursive aperture rather than a stack of luminous rectangles. Early realities remain
// readable; deeper ones acquire different clocks, perspective, rotation, fog and chromatic delay.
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

float box_distance(vec2 point, vec2 half_size) {
	vec2 delta = abs(point) - half_size;
	return max(delta.x, delta.y);
}

vec3 layer_palette(float layer) {
	vec3 spectral = 0.52 + 0.48 * cos(vec3(0.15, 2.25, 4.35) + layer * 1.07 + phase * 0.12 * direction);
	float spectral_mix = smoothstep(1.0, 6.0, layer) * 0.48;
	return mix(accent_color.rgb, spectral, spectral_mix);
}

void fragment() {
	vec2 source_uv = SCREEN_UV;
	vec2 local = SCREEN_UV - vec2(0.5);
	vec3 aperture_light = vec3(0.0);
	float contact_shadow = 0.0;
	float wall_occlusion = 0.0;
	float entered_layers = 0.0;
	float active = 1.0;
	float collapse_front = (1.0 - collapse_wave) * float(MAX_LAYERS + 1);

	for (int index = 0; index < MAX_LAYERS; index++) {
		float layer = float(index);
		float available = clamp(recursion_depth - layer, 0.0, 1.0) * active;
		float instability = smoothstep(1.5, 6.0, layer) * (0.30 + event_energy * 0.70);
		float layer_phase = phase * (0.48 + layer * 0.14) + layer * 2.399 + direction * layer * 0.41;

		// The first layers preserve the UI. Deeper realities become smaller, less centered and no
		// longer share one vanishing point, avoiding the look of identical monitor frames.
		float scale = mix(0.655, 0.565, smoothstep(0.0, 6.0, layer));
		vec2 drift = vec2(cos(layer_phase * 0.71), sin(layer_phase * 0.89));
		drift *= 0.006 + instability * 0.018;
		float perspective = 1.0 + local.y * (0.075 + instability * 0.16 * sin(layer_phase * 0.63));
		vec2 portal = local - drift;
		portal.x /= max(perspective, 0.72);
		float rotation = sin(layer_phase) * (0.005 + instability * 0.052) * direction;
		portal = rotate_2d(rotation) * portal;
		portal.x += portal.y * sin(layer_phase * 0.47) * instability * 0.055;

		vec2 child = portal / scale;
		float edge_distance = box_distance(child, vec2(0.5));
		float pixel = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y) / scale;
		float feather = pixel * (2.2 + layer * 0.45);
		float inside = 1.0 - smoothstep(-feather, feather, edge_distance);
		float enter = available * inside;

		// Thin grazing light plus broad dark contact gives each aperture thickness without the heavy
		// neon rectangles visible in v1. The outermost rim is deliberately the quietest.
		float rim = 1.0 - smoothstep(feather * 0.35, feather * 1.7, abs(edge_distance));
		float outer_rim_weight = mix(0.28, 1.0, smoothstep(0.0, 3.0, layer));
		float chain_flash = exp(-pow((collapse_front - layer) * 1.35, 2.0)) * step(0.001, collapse_wave);
		vec3 palette = layer_palette(layer);
		aperture_light += palette * rim * available * active * outer_rim_weight * (0.035 + event_energy * 0.14 + chain_flash * 0.55);

		float outside_distance = max(edge_distance, 0.0);
		float contact = (1.0 - smoothstep(0.0, pixel * 13.0, outside_distance)) * (1.0 - inside);
		contact_shadow += contact * available * active * (0.18 + layer * 0.018);

		// A soft asymmetric wall is visible just outside the doorway. Its shading follows the nearest
		// face, creating actual depth and occlusion instead of another outline.
		float wall = (1.0 - smoothstep(pixel * 2.0, 0.115, outside_distance)) * (1.0 - inside);
		float face = step(abs(child.y), abs(child.x));
		float wall_light = mix(0.32 + child.y * 0.18, 0.46 + child.x * direction * 0.16, face);
		wall_occlusion += wall * available * active * clamp(1.0 - wall_light, 0.20, 0.82) * 0.16;

		// Independent displacement is a perceptual clock offset. Safe inset sampling prevents border
		// pixels from stretching into the broad top and bottom glow bands seen in v1.
		vec2 time_slip = vec2(sin(layer_phase * 1.31), cos(layer_phase * 0.87));
		time_slip *= SCREEN_PIXEL_SIZE * (1.2 + layer * 2.0) * event_energy;
		vec2 safe_inset = SCREEN_PIXEL_SIZE * (5.0 + layer * 0.8);
		vec2 nested_uv = clamp(child + vec2(0.5) + time_slip, safe_inset, vec2(1.0) - safe_inset);
		source_uv = mix(source_uv, nested_uv, enter);
		local = child;
		entered_layers += enter;
		active *= inside * step(layer + 0.001, recursion_depth);
	}

	float normalized_depth = entered_layers / float(MAX_LAYERS);
	vec2 radial = SCREEN_UV - vec2(0.5);
	float chroma_strength = (event_energy * 1.25 + abs(depth_velocity) * 0.58 + collapse_wave * 1.8) * normalized_depth;
	vec2 chroma = normalize(radial + vec2(0.0001)) * SCREEN_PIXEL_SIZE * (1.5 + entered_layers * 1.25) * chroma_strength;
	float mip = clamp(entered_layers * 0.13 + abs(depth_velocity) * 0.32, 0.0, 1.8);
	vec3 nested;
	nested.r = textureLod(screen_texture, clamp(source_uv + chroma, vec2(0.0), vec2(1.0)), mip).r;
	nested.g = textureLod(screen_texture, source_uv, mip * 0.35).g;
	nested.b = textureLod(screen_texture, clamp(source_uv - chroma, vec2(0.0), vec2(1.0)), mip).b;

	// The final reality has an invisible gravitational focus rather than a drawn portal. A broad,
	// edgeless warp bends nearby content very slightly; there is no persistent ring or dark oval.
	float deep_presence = smoothstep(4.2, 6.6, entered_layers);
	float viewport_aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.000001);
	vec2 focus_local = local * vec2(viewport_aspect, 1.0);
	float singularity_radius = length(focus_local);
	float lens_pull = pow(1.0 - smoothstep(0.0, 0.31, singularity_radius), 2.2) * deep_presence;
	vec2 lens_uv = clamp(source_uv + normalize(local + vec2(0.0001)) * lens_pull * 0.018, vec2(0.0), vec2(1.0));
	vec3 lensed = textureLod(screen_texture, lens_uv, 1.2 + lens_pull).rgb;
	nested = mix(nested, lensed, lens_pull * 0.28);
	nested *= 1.0 - lens_pull * 0.055;
	// Completion exposes the focus for only a moment as a pin-point, never as an ellipse.
	float focus_flash = exp(-pow(singularity_radius * 72.0, 2.0)) * deep_presence * pow(collapse_wave, 2.0);
	nested += layer_palette(entered_layers) * focus_flash * 1.4;

	// A restrained spatial caustic accompanies the layer-by-layer collapse flash.
	float radius = length(radial * vec2(1.0, 1.72));
	float wave_position = (1.0 - collapse_wave) * 0.78;
	float wave = exp(-pow((radius - wave_position) * 34.0, 2.0)) * step(0.001, collapse_wave);
	vec3 source = texture(screen_texture, SCREEN_UV).rgb;
	nested = mix(nested, nested * layer_palette(floor(entered_layers)), normalized_depth * 0.08);
	nested *= 1.0 - clamp(contact_shadow + wall_occlusion, 0.0, 0.48);
	nested += aperture_light;
	nested += layer_palette(entered_layers) * wave * (0.08 + collapse_wave * 0.26);
	// Deep realities lose a little exposure into volumetric darkness, preserving readable early UI.
	nested *= 1.0 - normalized_depth * 0.10;

	float visible_amount = smoothstep(0.0, 0.06, recursion_depth);
	vec3 result = mix(source, nested, visible_amount);
	COLOR = vec4(result, 1.0);
}
