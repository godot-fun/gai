shader_type spatial;
render_mode unshaded;

uniform vec3 color_1 : source_color = vec3(0, 0.12, 0.27);
uniform vec3 color_2 : source_color = vec3(0.63, 0.78, 1);
uniform float skim;
uniform bool ocean;
uniform bool aurora;
uniform float backlight;
uniform float elapsed;
uniform float shell_ratio = 1.06;
uniform float alpha : hint_range(0, 1) = 0.3;
uniform float amount : hint_range(0, 10) = 4.5;
uniform float intensity : hint_range(0, 10) = 4.0;

varying float thickness;
varying vec3 surface_point;
varying vec3 eye;
varying vec3 sunlight;

void vertex() {
	// Compress the outer, optically thin layers on a low pass. The shell stays
	// outside the ground and below the eye even on the night-side plunge.
	thickness = mix(shell_ratio, 1.036, skim);
	VERTEX *= thickness / shell_ratio;
	surface_point = VERTEX * shell_ratio;
	eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye *= shell_ratio / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	sunlight = normalize((VIEW_MATRIX * vec4(-MODEL_MATRIX[3].xyz, 0.0)).xyz);
}

// Integrate light through a thin curtain aligned with an oblique magnetic
// axis. Each height intersects the ray at a different longitude near the limb.
vec3 polar_light(vec3 point, vec3 origin) {
	vec3 ray = normalize(point - origin);
	vec3 tangent = origin - ray * dot(ray, origin);
	float radius2 = dot(tangent, tangent);
	vec3 axis = normalize(vec3(0.49, -0.54, -0.69));
	vec3 emission = vec3(0.0);
	for (int i = 0; i < 17; i++) {
		float t = (float(i) + 0.5) / 17.0;
		float layer = 1.003 + t * 0.031;
		float chord = layer * layer - radius2;
		if (chord < 0.0) {
			continue;
		}
		vec3 n = (tangent - ray * sqrt(chord)) / layer;
		float along = dot(n, vec3(0.74, 0.03, 0.64));
		float fold = 0.019 * sin(along * 32.0 + elapsed * 0.36);
		fold += 0.008 * sin(along * 97.0 - elapsed * 0.82 + 3.0 * n.y);
		float dist = abs(dot(n, axis)) - 0.868 + fold;
		float raylets = 0.73 + 0.27 * sin(359.0 * along + 4.1 * sin(56.0 * along) + elapsed * 1.7);
		float curtain = exp(-abs(dist) * 127.0) * raylets * sin(t * PI);
		emission += mix(vec3(0.15, 1.0, 0.86), vec3(0.51, 0.28, 1.0), t * t) * curtain;
	}
	return emission;
}

void fragment() {
	// Measure the ray's closest approach in body radii. The luminous limb sits at
	// the ground silhouette, rather than at the outer edge of the transparent mesh.
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float impact = thickness * sqrt(max(0.0, 1.0 - facing * facing));
	float altitude = max(0.0, impact - 1.0) / max(thickness - 1.0, 0.001);
	float density = exp(-amount * altitude) * (1.0 - smoothstep(0.7, 1.0, altitude));
	float column = density * exp(-max(0.0, 1.0 - impact) * 11.0);
	float side = smoothstep(-0.52, 0.56, dot(n - facing * VIEW, sunlight));
	vec3 twilight = mix(color_1, color_2, 0.39 + 0.33 * column);
	ALBEDO = mix(twilight, color_2 * 1.34, side);
	ALPHA = min(0.90, alpha * column * intensity * (0.085 + side * 0.19));
	if (backlight > 0.0) {
		float thin = exp(-4.29 * altitude - 26.0 * max(0.0, 1.0 - impact));
		vec3 band = mix(vec3(0.011, 0.36, 1.0), vec3(0.29, 0.99, 1.0), thin);
		ALBEDO = mix(ALBEDO, band, backlight);
		ALPHA = mix(ALPHA, 0.83 * thin, backlight);
	}
	if (ocean && skim > 0.0) {
		float front = pow(max(dot(-VIEW, sunlight), 0.0), 22.0);
		float horizon = smoothstep(-0.32, 0.09, dot(n - facing * VIEW, sunlight));
		float dawn = front * horizon;
		vec3 sky = mix(vec3(0.03, 0.14, 0.43), vec3(0.21, 0.69, 1.0), side);
		vec3 amber = mix(vec3(1.0, 0.88, 0.57), vec3(1.0, 0.27, 0.061), smoothstep(0.0, 0.43, altitude));
		sky = mix(sky, amber, dawn * exp(-2.3 * altitude));
		ALBEDO = mix(ALBEDO, sky, skim);
		float veil = exp(-altitude * 3.5 - 34.0 * max(0.0, 1.0 - impact));
		ALPHA = mix(ALPHA, min(0.96, (0.38 + 0.32 * side + 0.52 * dawn) * veil), skim);
	}
	if (aurora && skim > 0.0 && impact > 0.95) {
		vec3 auroral = polar_light(surface_point, eye);
		float value = min(0.71, 0.21 * length(auroral)) * skim * smoothstep(0.95, 1.01, impact);
		vec3 hue = auroral / max(0.001, max(auroral.r, max(auroral.g, auroral.b)));
		float opacity = value + ALPHA * (1.0 - value);
		ALBEDO = mix(ALBEDO, hue, value / max(0.001, opacity));
		ALPHA = opacity;
	}
}
