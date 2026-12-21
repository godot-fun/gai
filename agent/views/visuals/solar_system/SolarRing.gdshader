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

void vertex() {
	ring_position = VERTEX.xy;
	to_sun = normalize(-MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX));
}

void fragment() {
	vec2 local = ring_position;
	float radius = length(local);
	float aa = max(fwidth(radius), 0.001);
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
	ALBEDO = tint * brightness * light * (0.83 + bands * 0.26);
	ALPHA = clamp(edge * density * opacity, 0.0, 1.0);
}
