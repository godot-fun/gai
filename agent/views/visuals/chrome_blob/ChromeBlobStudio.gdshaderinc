// A strip light reflected by a curved surface. Antialias in reflection space
// so the narrowest catchlights soften in a fold instead of flickering.
float strip(float x, float width, float feather) {
	float aa = max(feather, 0.66 * fwidth(x));
	return smoothstep(-width - aa, -width + aa, x) - smoothstep(width - aa, width + aa, x);
}

// At grazing angles the two edges of a narrow white softbox resolve
// into slightly different colours. Keep the broad reflections neutral.
vec3 edge_light(float x, float width, float feather, float offset) {
	float aa = max(feather, 0.66 * fwidth(x));
	vec3 band = x + vec3(-offset, 0.0, offset);
	return smoothstep(-width - aa, -width + aa, band) - smoothstep(width - aa, width + aa, band);
}

// Distant panels and nearby strip lights have different parallax.
// Locate the intersection on the spherical set around the camera target.
vec3 panel_direction(vec3 ray, vec3 origin) {
	float along = dot(ray, origin);
	return origin + ray * (sqrt(1.0 - dot(origin, origin) + along * along) - along);
}

// Opposite sides of a fold see the same moving cards from
// different points. The second reflection uses broader light profiles.
struct Studio {
	vec3 distant;
	vec3 nearby;
	float height;
	float left;
	float right;
	float intensity;
};

Studio project_lights(vec3 ray, vec3 point) {
	float depth = smoothstep(0.0, 1.0, form_weights[0]);
	vec3 origin = studio_frame * point * (depth * smoothstep(0.0, 0.76, blob_time));
	vec3 r = panel_direction(ray, origin * 0.042);
	vec3 close = panel_direction(ray, origin * 0.128);
	close.xy = rotate(depth * 0.13 * sin(0.64 * blob_time - 0.77)) * close.xy;
	// Curve the two diffusers slightly. Light travels along the nearer one.
	float bend = 0.078 * (r.x * r.x - 0.36) + 0.037 * r.x * r.z;
	float y = r.y + 0.135 * r.z + bend * depth;
	float left = close.x + 0.46 * close.z - 0.23 * close.y;
	left += depth * (0.055 * close.z - 0.135 * close.y * close.y + 0.064 * sin(0.74 * blob_time));
	float right = close.z + 0.29 * close.x + 0.24 * close.y - depth * 0.08 * (close.y * close.y - 0.3);
	float along = close.y - 0.66 * sin(0.94 * blob_time - 0.12);
	float pool = 1.0 + depth * (1.53 * exp2(-7.6 * along * along) - 0.82);
	return Studio(r, close, y, left, right, pool);
}

// A bank of silver panels above a dark sweep. Negative space between the
// panels gives the reflections long, uninterrupted lines to describe the folds.
vec3 studio(vec3 ray, vec3 tint, float facing) {
	Studio lights = project_lights(ray, stage_point);
	vec3 r = lights.distant;
	vec3 close = lights.nearby;
	float shift = 0.0012 + 0.0041 * (1.0 - facing);
	float x = r.x;
	float y = lights.height;
	vec3 ice = mix(vec3(0.14, 0.29, 1.0), tint, 0.37);
	vec3 sky = vec3(0.76, 0.85, 1.0);
	vec3 silver = vec3(0.94, 0.96, 1.0);
	vec3 color = vec3(0.012, 0.019, 0.036);

	// Skylight, with a soft gradient on one side and a sharp diffuser lip.
	float panel = strip(y - 0.445, 0.26, 0.018);
	color += sky * panel * smoothstep(-1.06, 0.48, x) * 0.34;
	color += silver * panel * (1.60 - 1.48 * smoothstep(0.12, 0.46, y)) * (0.87 - 0.62 * x);
	color += vec3(1.0) * edge_light(y - 0.187, 0.012, 0.009, shift) * (0.58 - x * 0.48);
	color += vec3(0.47, 0.72, 1.0) * strip(y - 0.142, 0.006, 0.005) * 0.73;
	color += silver * smoothstep(0.6, 1.0, y) * 0.49;

	// A curved floor with bounce cards on opposite sides of the set.
	float plinth = 1.0 - smoothstep(-0.445, -0.393, y);
	color += sky * plinth * (1.0 - 0.82 * smoothstep(0.46, 1.0, -y)) * (0.78 + 0.57 * x);
	color += vec3(1.0) * edge_light(y + 0.442, 0.019, 0.014, shift) * (1.08 + 0.97 * x);
	color += vec3(0.43, 0.52, 0.99) * strip(y + 0.273, 0.034, 0.036) * smoothstep(-0.38, 0.7, x);
	color += silver * edge_light(y + 0.215, 0.009, 0.006, -0.81 * shift) * smoothstep(-0.16, 0.81, x);
	color += vec3(1.0, 0.71, 0.54) * strip(y + 0.37, 0.018, 0.014) * smoothstep(-0.16, 0.91, -x);
	color += vec3(1.0, 0.91, 0.82) * smoothstep(0.37, 0.81, -y) * smoothstep(0.26, 0.86, -x) * 1.45;
	color += silver * strip(y + 0.68, 0.036, 0.021) * smoothstep(-0.13, 0.76, x) * 1.10;

	// Two tilted vertical softboxes meet at a deep blue edge. Their shapes
	// come from projected directions rather than circles around light vectors.
	float left_mask = smoothstep(0.04, 0.22, -close.x) * smoothstep(0.14, 0.61, close.z);
	color += mix(ice, sky, 0.21) * strip(lights.left + 0.28, 0.13, 0.095) * left_mask;
	color += silver * edge_light(lights.left + 0.13, 0.031, 0.016, -1.17 * shift) * left_mask * (1.89 * lights.intensity);
	color += silver * edge_light(lights.left + 0.025, 0.008, 0.009, -0.81 * shift) * left_mask * (1.16 * lights.intensity);
	color += vec3(1.0, 0.87, 0.88) * strip(lights.left + 0.75, 0.037, 0.023) * left_mask;
	float right = lights.right;
	float rim = smoothstep(0.28, 0.92, close.x);
	color += ice * strip(right, 0.39, 0.28) * rim * 0.75;
	color += tint * strip(right - 0.02, 0.12, 0.072) * rim * 0.93;
	color += vec3(0.95, 1.0, 1.0) * edge_light(right + 0.094, 0.024, 0.015, 1.20 * shift) * rim * 2.5;
	color += tint * strip(right + 0.35, 0.014, 0.009) * rim * 1.35;
	color += vec3(0.75, 0.44, 1.0) * strip(right - 0.51, 0.062, 0.078) * rim * 0.7;

	// A satin edge on the lower diffuser and its inner reflection.
	float rail = close.y + 0.118 - 0.083 * close.x + 0.265 * close.z;
	float falloff = smoothstep(0.26, 0.96, -close.z);
	color += sky * strip(rail, 0.061, 0.09) * 0.12 * falloff;
	color += mix(ice, silver, 0.67) * edge_light(rail + 0.054, 0.007, 0.012, shift) * 1.12 * falloff;
	color += ice * strip(rail + 0.086, 0.005, 0.009) * 0.35 * falloff;
	color += mix(vec3(1.0, 0.70, 0.46), silver, 0.27) * strip(x - 0.18 - 0.17 * y, 0.025, 0.014) * falloff * 0.46 * smoothstep(0.0, 0.56, -y);

	// A feathered return card gives the dark side a moving gradient
	// without crossing the long reflections with another sharp line.
	float sweep = close.x + 0.24 * close.y - 0.17 + 0.24 * sin(0.67 * blob_time);
	float gate = smoothstep(0.0, 1.0, form_weights[0]) * smoothstep(0.18, 0.78, close.z) * (1.0 - smoothstep(0.21, 0.52, abs(close.y)));
	vec3 bounce = mix(vec3(0.14, 0.32, 0.87), vec3(0.92, 0.79, 0.74), smoothstep(-0.34, 0.32, close.y));
	color += bounce * gate * (strip(sweep, 0.18, 0.24) * 0.28 + strip(sweep + 0.149, 0.040, 0.062) * 0.08);

	// A soft key and the narrower return from its skirt.
	vec3 key = normalize(vec3(-0.49, 0.78, 0.39));
	float key_angle = dot(close, key);
	color += sky * smoothstep(0.59, 1.0, key_angle) * 0.73;
	color += vec3(1.0, 0.94, 0.89) * exp2(-460.0 * max(0.0, 1.0 - key_angle)) * 2.4;
	float pearl = dot(close, normalize(vec3(0.61, -0.381, 0.695)));
	color += mix(ice, silver, 0.78) * exp2(-379.0 * max(0.0, 1.0 - pearl)) * 1.12;
	color += silver * strip(r.z - 0.49, 0.128, 0.025) * strip(x + 0.36, 0.34, 0.026) * smoothstep(0.22, 0.82, y) * 1.78;
	color += vec3(1.0) * edge_light(y - 0.802, 0.018, 0.016, -shift) * smoothstep(-0.17, 0.39, x) * 1.97;
	color += vec3(0.65, 0.7, 1.0) * strip(x + 0.93, 0.006, 0.005) * 0.63;
	if (light_mode) {
		// Reflect the light background above and below a dark flag. Keep
		// a graphite band between the panels to define the silhouette.
		float sweep = smoothstep(0.18, 0.48, abs(y + 0.205));
		float skylight = smoothstep(0.41, 0.84, -x + 0.23 * r.z);
		color += silver * (0.018 + 0.36 * sweep + 0.245 * skylight);
		float card = y + 0.24 + 0.14 * x;
		float wall = smoothstep(-0.17, 0.47, -x) * smoothstep(-0.61, 0.63, r.z);
		color += sky * wall * (0.45 * strip(card, 0.073, 0.036) + 0.86 * strip(card - 0.119, 0.008, 0.01));
	}
	return color;
}

// All outgoing rays see the same moving lights, including second bounces.
vec3 studio_direction(vec3 ray) {
	return studio_frame * ray;
}

vec3 bounce_light(vec3 ray, vec3 point) {
	Studio lights = project_lights(ray, point);
	vec3 r = lights.distant;
	float y = lights.height;
	float panel = smoothstep(0.13, 0.23, y) * (1.0 - smoothstep(0.25, 0.81, y));
	float floor_panel = (1.0 - smoothstep(-0.53, -0.36, y)) * (0.89 + 0.49 * r.x);
	float light = 1.35 * panel + floor_panel + 0.24 * smoothstep(0.35, 0.98, y);
	light += 1.85 * exp2(-295.0 * (y - 0.20) * (y - 0.20));
	light += 0.93 * exp2(-212.0 * (y + 0.45) * (y + 0.45));
	float card = lights.left + 0.13;
	light += 1.75 * exp2(-236.0 * card * card) * smoothstep(0.23, 0.66, lights.nearby.z) * lights.intensity;
	float side = smoothstep(0.21, 0.68, lights.nearby.x) * (1.0 - smoothstep(0.07, 0.54, abs(lights.right)));
	return vec3(0.014, 0.018, 0.038) + light * vec3(0.75, 0.86, 1.0) + side * mix(vec3(0.38, 0.51, 1.0), accent_color.rgb, 0.42);
}

// Intersect the mirror ray with the illuminated arc of the dial. The
// inscription stays in screen space while the studio is fixed in the world.
vec3 dial_reflection(vec3 point, vec3 ray) {
	vec2 head = vec2(dial_light.x, -dial_light.y);
	float depth = (point.z + 0.18) / max(0.045, -ray.z);
	vec2 projected = point.xy + ray.xy * depth;
	float distance = length(projected);
	float side = dot(head, projected) / max(distance, 0.001);
	float forward = smoothstep(0.0, 0.08, depth) * smoothstep(0.03, 0.14, -ray.z);
	float arc = smoothstep(0.76, 0.998, side);
	float band = strip(distance - 2.02, 0.033, 0.018);
	float diffuse = 1.0 - smoothstep(0.0, 0.32, abs(distance - 2.02));
	float halo = smoothstep(0.61, 0.99, dot(head, normalize(point.xy + vec2(0.00001))));
	vec3 color = mix(vec3(0.28, 0.46, 1.0), accent_color.rgb, 0.80);
	// Place a dim copy of the divisions in front of the chrome. Only the
	// small section lit by the moving cursor should resolve in the mirror.
	vec2 lens = point.xy + ray.xy * ((2.55 - point.z) / max(0.03, ray.z));
	float focus = length(lens);
	float front = smoothstep(0.03, 0.36, ray.z);
	vec2 direction = lens / max(focus, 0.0001);
	float angle = atan(lens.y, lens.x + 0.00001);
	float spacing = length(fwidth(direction));
	float divisions = strip(sin(12.0 * angle), 0.068, 0.038);
	float ticks = strip(sin(72.0 * angle), 0.23, 0.22);
	float track = strip(focus - 1.956, 0.013, 0.016);
	float ring = strip(focus - 1.922, 0.007, 0.005);
	float corners = smoothstep(0.07, 0.16, abs(sin(2.0 * angle)));
	float markers = strip(focus - 1.88, 0.054, 0.009) * divisions * (1.0 - smoothstep(0.04, 0.14, spacing));
	markers += strip(focus - 1.904, 0.024, 0.008) * ticks * (1.0 - smoothstep(0.005, 0.022, spacing));
	float segment = smoothstep(0.83, 1.0, dot(head, direction));
	float glint = strip(focus - 2.02, 0.013, 0.014);
	float tail = dot(vec2(-head.y, head.x), direction);
	float arc_light = segment * smoothstep(-0.04, 0.075, tail) * (1.0 - smoothstep(0.18, 0.57, tail));
	float bloom = exp2(-165.0 * (focus - 2.01) * (focus - 2.01));
	vec3 alloy = mix(vec3(0.61, 0.77, 1.0), color, 0.44);
	vec3 dial = alloy * front * (0.014 + (1.22 + 0.52 * dial_light.z) * segment) * (0.48 * track * corners + 0.09 * ring + 0.73 * markers);
	dial += color * front * arc_light * (1.07 + dial_light.z) * (0.67 * glint + 0.17 * bloom);
	return dial + color * (0.85 + 0.95 * dial_light.z) * (forward * arc * (1.13 * band + 0.34 * diffuse) + 0.22 * halo * smoothstep(0.99, 1.64, length(point.xy)));
}

// Two-point Gaussian quadrature along the reflection's travel. The
// studio is in world space and the dial moves with the camera. Integrate
// after highlight roll-off, then undo it for secondary reflections.
vec3 exposed_light(vec3 r, vec3 reflected, vec3 point, float facing, float shade) {
	vec3 studio_step = 0.28867513 * shutter_travel;
	vec3 dial_step = 0.28867513 * dial_travel;
	vec3 early = studio(normalize(r - studio_step), accent_color.rgb, facing);
	early += dial_reflection(point, normalize(reflected - dial_step));
	if (shutter == 0.0 || bead > 0.5) {
		return early;
	}
	vec3 late = studio(normalize(r + studio_step), accent_color.rgb, facing);
	late += dial_reflection(point, normalize(reflected + dial_step));
	float gain = max(shade * reflection_gain, 0.25);
	vec3 light = 0.5 * (exp(-gain * early) + exp(-gain * late));
	return -log(max(light, vec3(0.00001))) / gain;
}
