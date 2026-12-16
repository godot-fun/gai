// Only the fraction of the source above the tangent illuminates the lens.
// The atmosphere catches the first warm rays before the star clears the limb.
uniform vec2 optical_center;

float solar_height() {
	float rise = flyby ? smoothstep(0.08, 2.1, elapsed) : smoothstep(0.66, 1.56, elapsed);
	return 0.007 + 0.0105 * sin(0.61 * elapsed) - 0.038 * (1.0 - rise);
}

vec2 sun_center() {
	return normalize(key_light.xy) * vec2(1.0, -1.0) * (1.0 + solar_height());
}

float sunlight_amount() {
	float height = solar_height();
	float occlusion = smoothstep(-0.019, 0.012, height);
	float strength = 0.019 + 0.981 * occlusion;
	return light_theme ? 0.12 : strength * (0.82 + 0.18 * sin(elapsed * 0.61));
}

vec3 sun_color() {
	float sunrise = 1.0 - smoothstep(-0.028, 0.016, solar_height());
	return mix(vec3(0.85, 0.96, 1.0), vec3(1.0, 0.59, 0.30), sunrise);
}

vec3 solar_glare(vec2 p) {
	vec2 d = p - sun_center();
	float radius = length(d);
	if (radius > 0.72) {
		return vec3(0.0);
	}
	float angle = atan(d.y, d.x);
	float blades = pow(abs(cos(angle * 5.0 + 0.29)), 61.0);
	float beam_length = 0.042 + 0.156 * blades;
	float corona = (0.32 + energy * 0.12) * bell(radius / beam_length);
	vec3 hot = sun_color();
	vec3 light = hot * (corona + 2.48 * bell(radius * 37.0));
	light += mix(cold, beam, 0.44) * 0.43 * exp(-radius * 6.9);
	light += hot * (0.72 * bell(d.y * 215.0) * bell(d.x * 2.61) + 0.18 * bell(d.y * 57.0) * bell(d.x * 4.35));
	return light * sunlight_amount() * (1.0 - smoothstep(0.55, 0.72, radius));
}

vec3 outer_glare(vec2 p) {
	vec2 d = p - sun_center();
	float radius = length(d);
	float plume = bell(radius * 1.96) * smoothstep(0.88, 1.18, length(p));
	float ray = exp(-abs(d.x) * 1.65) * (bell(d.y * 168.0) + 0.17 * bell(d.y * 35.0));
	float chroma = bell((d.y - 0.013) * 241.0) * bell((d.x + 0.18) * 2.45);
	float spokes = 0.5 + 0.5 * sin(atan(d.y, d.x) * 51.0);
	vec3 light = mix(cold, beam, 0.29) * plume * (0.44 + 0.045 * spokes);
	light += mix(cold, beam, 0.78) * (0.76 * ray + 0.23 * chroma);
	return light * sunlight_amount();
}

// Internal lens reflections travel opposite the light source through the
// frame's optical center. Retain the smallest ones only in close shots.
vec3 lens_reflection(vec2 p) {
	vec2 axis = sun_center() - optical_center;
	vec2 uv = p - optical_center;
	float iris = length(uv + 0.72 * axis);
	float red = length(uv + 0.49 * axis);
	float highlight = pow(sunlight_amount(), 2.0) * smoothstep(0.13, 0.56, length(axis));
	vec3 color = mix(beam, cold, 0.45) * (0.071 * bell(iris * 8.6) + 0.036 * bell((iris - 0.089) * 128.0));
	color += vec3(1.0, 0.45, 0.21) * (0.057 * bell(red * 17.0) + 0.051 * bell((red - 0.04) * 121.0));
	if (flyby) {
		color += beam * (0.16 * bell(length(uv + 0.78 * axis) * 96.0) + 0.04 * bell(length(uv + 0.89 * axis) * 19.0));
	}
	return color * highlight * (flyby ? 1.0 : 0.58);
}
