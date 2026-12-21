shader_type spatial;
render_mode unshaded;

uniform vec3 color_1 : source_color = vec3(0, 0.12, 0.27);
uniform vec3 color_2 : source_color = vec3(0.63, 0.78, 1);
uniform float shell_ratio = 1.06;
uniform float alpha : hint_range(0, 1) = 0.3;
uniform float amount : hint_range(0, 10) = 4.5;
uniform float intensity : hint_range(0, 10) = 4.0;

varying vec3 sunlight;

void vertex() {
	sunlight = normalize((VIEW_MATRIX * vec4(-MODEL_MATRIX[3].xyz, 0.0)).xyz);
}

void fragment() {
	// Measure the ray's closest approach in body radii. The luminous limb sits at
	// the ground silhouette, rather than at the outer edge of the transparent mesh.
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float impact = shell_ratio * sqrt(max(0.0, 1.0 - facing * facing));
	float altitude = max(0.0, impact - 1.0) / max(shell_ratio - 1.0, 0.001);
	float density = exp(-amount * altitude) * (1.0 - smoothstep(0.7, 1.0, altitude));
	float column = density * exp(-max(0.0, 1.0 - impact) * 11.0);
	float side = smoothstep(-0.52, 0.56, dot(n - facing * VIEW, sunlight));
	vec3 twilight = mix(color_1, color_2, 0.39 + 0.33 * column);
	ALBEDO = mix(twilight, color_2 * 1.34, side);
	ALPHA = min(0.90, alpha * column * intensity * (0.085 + side * 0.19));
}
