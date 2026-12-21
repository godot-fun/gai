shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Flat annulus for Saturn's rings. The owning node scales a unit QuadMesh (size 2 × 2), so VERTEX
// stays inside the unit disc and every radius below is a fraction of the ring's outer edge.

uniform vec4 inner_color : source_color = vec4(0.82, 0.74, 0.62, 1.0);
uniform vec4 outer_color : source_color = vec4(0.95, 0.90, 0.78, 1.0);
uniform float inner_radius : hint_range(0.0, 1.0) = 0.55;
uniform float outer_radius : hint_range(0.0, 1.0) = 0.98;
uniform float opacity : hint_range(0.0, 1.0) = 0.75;
uniform float band_frequency = 42.0;
uniform float band_contrast : hint_range(0.0, 1.0) = 0.55;
uniform float brightness : hint_range(0.0, 3.0) = 1.0;
uniform bool ice_rings = false;
uniform float backlight;
uniform float sun_radius;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;

// Fragment-stage VERTEX is in view space, so the ring radius must be measured in the vertex stage.
varying vec2 ring_position;
varying vec3 to_sun;

// Suppress frequencies above the pixel footprint when the ring is nearly edge-on.
float band_noise(float radius, float footprint) {
	float fine = 1.0 - smoothstep(0.006, 0.021, footprint);
	float wide = sin(radius * band_frequency) * (1.0 - smoothstep(0.017, 0.045, footprint));
	float grain = sin(radius * 286.0 + 1.5 * cos(radius * 76.0)) + 0.6 * sin(radius * 517.0);
	float grooves = sin(radius * 1138.0 + 2.2 * sin(radius * 140.0));
	float detail = 1.0 - smoothstep(0.0012, 0.004, footprint);
	return clamp(0.53 + 0.28 * wide + 0.19 * grain * fine + 0.12 * grooves * detail, 0.0, 1.0);
}

// The narrow, widely separated rings of Uranus can be smaller than a pixel.
// Conserve their brightness across partial pixel coverage at a grazing angle.
float strand(float r, float center, float half_width, float footprint) {
	float distance_to_band = abs(r - center);
	float aa = 0.55 * footprint;
	float covered = min(half_width, distance_to_band + aa) - max(-half_width, distance_to_band - aa);
	return clamp(covered / (2.0 * aa), 0.0, 1.0);
}

void vertex() {
	ring_position = VERTEX.xy;
	to_sun = normalize(-MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX));
}

void fragment() {
	vec2 local = ring_position;
	float radius = length(local);
	float aa = max(fwidth(radius), ice_rings ? 0.00018 : 0.001);
	float edge = smoothstep(inner_radius - aa, inner_radius + aa, radius)
			* (1.0 - smoothstep(outer_radius - aa, outer_radius + aa, radius));
	float bands = band_noise(radius, aa);
	float gap = 1.0 - smoothstep(max(0.0, 0.016 - aa), 0.016 + aa, abs(radius - 0.816));
	float encke = 1.0 - smoothstep(0.0, 0.008 + aa, abs(radius - 0.94));
	float density = mix(1.0 - band_contrast, 1.0, bands);
	density *= 0.35 + 0.65 * smoothstep(0.625 - aa, 0.642 + aa, radius);
	density *= 1.0 - gap * min(0.94, 0.032 / aa);
	density *= 1.0 - encke * min(0.65, 0.012 / aa);
	density *= 1.0 - 0.26 * smoothstep(0.81, 0.85, radius);
	// Saturn casts a penumbra onto the half of the annulus facing away from the Sun.
	vec3 pos = vec3(local, 0.0);
	float clearance = length(pos + to_sun * max(0.0, -dot(pos, to_sun)));
	float light = mix(0.23, 1.0, smoothstep(0.32, 0.52, clearance));
	vec3 tint = mix(inner_color.rgb, outer_color.rgb, smoothstep(inner_radius, outer_radius, radius));
	if (ice_rings) {
		float dust = 0.056 * smoothstep(0.57, 0.68, radius) * (1.0 - smoothstep(0.76, 0.89, radius));
		float strands = 0.32 * strand(radius, 0.625, 0.002, aa);
		strands += 0.65 * strand(radius, 0.674, 0.003, aa);
		strands += 0.39 * strand(radius, 0.699, 0.0018, aa);
		strands += 0.50 * strand(radius, 0.728, 0.0028, aa);
		strands += 0.56 * strand(radius, 0.771, 0.002, aa);
		strands += 0.35 * strand(radius, 0.802, 0.0018, aa);
		strands += 0.87 * strand(radius, 0.841 + 0.006 * local.y, 0.005, aa);
		density = dust + strands;
		tint = mix(vec3(0.31, 0.58, 0.67), vec3(0.78, 0.98, 0.98), strands);
		if (backlight > 0.0) {
			// Measure the star's chord on the actual viewing ray. Dust
			// scatters forward outside the disc, dense ice absorbs inside it.
			vec3 star = VIEW_MATRIX[3].xyz;
			float sun = length(cross(normalize(VERTEX), star)) / sun_radius;
			sun += step(0.0, -dot(VERTEX, star)) * 12.0;
			float disc = 1.0 - smoothstep(0.972, 1.014, sun);
			float fire = exp(-max(sun - 1.0, 0.0) * 1.78);
			float mist = smoothstep(0.53, 0.68, radius) * (1.0 - smoothstep(0.82, 0.91, radius));
			vec2 point = vec2(12.0 * radius, dot(local, vec2(2.15, -1.9)));
			float grit = texture(field, point * vec2(1.16, 0.43)).r;
			float luster = texture(field, 3.1 * local + grit * 0.07).r;
			float dust_light = 0.29 + 0.68 * grit + 0.52 * luster;
			float lanes = strand(radius, 0.762, 0.0013, aa) + strand(radius, 0.811, 0.00086, aa);
			lanes += strand(radius, 0.652, 0.0014, aa) + strand(radius, 0.691, 0.0011, aa);
			float cobbles = texture(field, local * 12.7 + vec2(0.43, 0.0)).r;
			float grain = texture(field, local * 29.2).r;
			float porosity = smoothstep(0.24, 0.69, 0.41 * cobbles + 0.46 * grain + 0.13 * grit);
			float crystal = min(1.0, strands * 1.26 + lanes * 0.64) * (0.46 + 0.59 * porosity);
			float thin = abs(sin(radius * 513.0 + 1.41 * grit));
			float lines = (1.0 - smoothstep(0.03, 0.24, thin)) * (1.0 - smoothstep(0.0008, 0.0038, aa));
			float halo = (0.24 + 0.28 * lines) * mist * dust_light;
			halo += 0.24 * exp(-abs(radius - 0.841 - 0.006 * local.y) * 33.0);
			float sparks = smoothstep(0.64, 0.86, 0.65 * grain + 0.35 * cobbles) * mist;
			halo += sparks * 0.71;
			float ice = clamp(crystal * (0.59 + 0.57 * grit) + halo, 0.0, 1.0);
			vec3 cold = mix(vec3(0.07, 0.21, 0.44), vec3(0.41, 0.82, 0.99), crystal);
			cold *= 0.98 + 0.71 * smoothstep(0.64, 0.88, luster);
			vec3 warm = vec3(1.0, 0.65, 0.32) * (0.78 + 1.26 * crystal);
			vec3 scatter = mix(cold, warm, fire) + fire * vec3(0.45, 0.23, 0.11) + sparks;
			// Loose grains transmit most of the light. Keep the hot
			// gaps visible between the silhouettes of the denser bands.
			vec3 ember = vec3(0.97, 0.29, 0.046) * (1.0 - smoothstep(0.0, 0.51, crystal));
			vec3 transmitted = mix(scatter, vec3(0.09, 0.028, 0.014) + ember, disc);
			float extinction = min(1.0, 1.58 * crystal + 0.57 * halo);
			tint = mix(tint, transmitted, backlight);
			density = mix(density, mix(ice, extinction, disc), backlight);
		}
	}
	ALBEDO = tint * brightness * light * (0.83 + bands * 0.26);
	// At arm's length this sheet resolves into the individual icy fragments.
	float sheet = ice_rings ? 1.0 : smoothstep(0.055, 0.49, length(VERTEX));
	ALPHA = sheet * clamp(edge * density * opacity, 0.0, 1.0);
}
