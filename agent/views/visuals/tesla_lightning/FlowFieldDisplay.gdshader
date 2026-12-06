shader_type canvas_item;
render_mode unshaded, blend_mix;

// Maps the flow-field trail buffer onto the UI palette. Red and green hold the two hue weights of
// the batch that painted each pixel (see FlowField.batch_swatch), so the accumulated paths keep the
// source sketch's two-colour batches while the actual colours come from the live theme.
//
// There is deliberately no opaque full-screen background: alpha follows the trail brightness only,
// so empty stretches stay fully transparent and chat text stays readable.

uniform vec3 current_color : source_color = vec3(0.36, 0.52, 0.88);
uniform vec3 drift_color : source_color = vec3(0.78, 0.36, 0.46);
uniform vec3 error_color : source_color = vec3(0.86, 0.24, 0.22);
uniform vec3 success_color : source_color = vec3(0.26, 0.78, 0.56);
// Overall thread alpha; the light theme uses less because ink colours already read darker.
uniform float density : hint_range(0.0, 2.0) = 1.0;
uniform float gain : hint_range(0.0, 4.0) = 1.25;
uniform float speed_heat : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 trail = texture(TEXTURE, UV);
	float brightness = trail.r + trail.g;
	float hue_weight = trail.r / max(brightness, 0.0001);
	// A single fresh stroke composites 60/255 like the source; crossings stack up and read bright.
	// The gain and the gamma below lift the faint tail of an old trail so paths keep their length
	// when they are painted over chat content instead of the source's own opaque canvas.
	float intensity = pow(clamp(brightness * gain, 0.0, 1.0), 0.8);

	vec3 thread_color = mix(current_color, drift_color, hue_weight);
	thread_color = mix(thread_color, success_color, success_pulse * 0.4);
	thread_color = mix(thread_color, error_color, failure_pulse * 0.6);

	// Keep the chat readable: trails thin out where the text sits and stay strongest at the frame.
	float radial = length((UV - vec2(0.5, 0.52)) * vec2(1.12, 1.0));
	float edge_weight = mix(0.6, 1.0, smoothstep(0.12, 0.72, radial));
	float alpha = intensity * density * edge_weight;
	alpha *= 0.85 + speed_heat * 0.3 + reasoning_energy * 0.12;

	COLOR = vec4(thread_color, clamp(alpha, 0.0, 0.75));
}
