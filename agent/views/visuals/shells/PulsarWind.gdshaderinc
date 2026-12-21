#include "PulsarFrame.gdshaderinc"

// Light from the spinning magnetic poles picks out successive folds of
// the ejecta. The observer crosses the near sides of several shells.
// A much dimmer, more distant hemisphere is still visible from inside.
vec4 wind_filament(vec3 direction, vec3 offset, float layer, float seconds, float close) {
	vec3 n = direction;
	n.xy = rotate(n.xy, 0.53 + layer * 1.17);
	n.yz = rotate(n.yz, 0.52 * sin(layer * 11.9));
	vec3 p = n * (2.84 + 0.31 * layer) + offset + layer * 12.24;
	p += vec3(0.027, -0.042, 0.019) * seconds;
	float a = cloud_sample(p) - 0.5;
	float b = cloud_sample(p.zxy * 2.35 + a * 1.27) - 0.5;
	float c = cloud_sample(p.yzx * 6.03 + b * 1.47 + a * 1.38) - 0.5;
	float d = cloud_sample(p * 14.73 + 1.96 * c + 1.33 * b) - 0.5;
	float e = cloud_sample(p.zxy * 36.18 + 1.57 * d + 1.68 * c) - 0.5;
	float tilt = n.y + 0.17 * sin(4.1 * n.x + layer + 0.08 * seconds);
	float h = tilt + 0.52 * a + 0.28 * b + 0.12 * c + 0.04 * d - 0.12 * layer;
	float cloud = a + 0.64 * b + 0.31 * c + 0.19 * d + 0.092 * e;
	float glow = bell(h * 3.37) * smoothstep(-0.32, 0.61, cloud);
	float silk = bell((cloud + 0.2 * h - 0.18) * 11.3) + 0.46 * bell((b + 0.53 * c - 0.13) * 22.0);
	float crest = shock(h + 0.05 * d + 0.013 * e, 0.008);
	float lace = glow * (0.12 + 0.83 * silk + 0.82 * e * e) + crest * smoothstep(-0.11, 0.51, cloud);
	float soot = smoothstep(0.02, 0.47, -b - 0.49 * d + 0.18 * c);
	float opacity = (0.80 * glow + 0.36 * lace + bell((h + 0.17) * 5.4) * soot) * (0.34 + 0.63 * close);
	vec3 blue = mix(vec3(0.145, 0.032, 0.54), vec3(0.016, 0.62, 0.97), smoothstep(-0.26, 0.33, a + 0.53 * d));
	vec3 rose = mix(vec3(0.61, 0.037, 0.22), vec3(0.98, 0.36, 0.18), smoothstep(-0.39, 0.58, b + c));
	vec3 color = mix(blue, rose, smoothstep(-0.14, 0.54, n.x + 0.21 * a + 0.3 * sin(3.5 * layer)));
	float beam = pow(abs(dot(direction, magnetic_axis)), 28.0);
	beam *= 1.0 - smoothstep(-22.0, -10.0, binary_orbit.x);
	vec3 illumination = (color + vec3(0.3, 0.73, 1.0) * beam) * lace * (1.16 + d);
	illumination += (vec3(0.056, 0.11, 0.29) + vec3(0.17, 0.54, 0.9) * beam) * glow * (0.62 + silk * 0.62);
	return vec4(illumination, exp(-opacity));
}

// Successive, slightly tilted sheets of the equatorial wind. Bright
// knots shear into trailing arcs while a wave runs out along each sheet.
// Their projected thickness changes as the orbit crosses the spin plane.
vec3 equatorial_wind(vec3 eye, vec3 ray, vec3 offset) {
	vec3 camera = eye / stellar_radii.x;
	float distance_to_core = length(camera);
	if (distance_to_core > 180.0) {
		return vec3(0.0);
	}
	float age = pulsar_path.x;
	vec3 light = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float layer = float(i) - 1.0;
		vec3 axis = normalize(wind_normal(layer));
		float denom = dot(ray, axis);
		if (abs(denom) < 0.014) {
			continue;
		}
		float depth = (0.092 * layer - dot(camera, axis)) / denom;
		vec3 p = camera + ray * depth;
		float r = length(p);
		if (depth <= 0.0 || r < 1.18 || r > 13.0) {
			continue;
		}
		vec2 arc = spin(normalize(p.xz), -wind_longitude(r, layer));
		vec3 q = vec3(arc.xy * 2.7, log(r) * 3.7 + layer * 0.93 - 0.36 * age) + offset;
		float a = cloud_sample(q) - 0.5;
		float b = cloud_sample(q.xzy * vec3(1.32, 3.7, 1.32) + 1.03 * a) - 0.5;
		float c = cloud_sample(q.zyx * vec3(12.7, 3.4, 3.4) + 1.72 * b) - 0.5;
		float d = cloud_sample(q.zxy * vec3(32.8, 6.8, 6.8) + 1.39 * c + a) - 0.5;
		float spiral = r - 2.41 + 0.41 * arc.y - 0.52 * a - 0.18 * b + 0.24 * layer;
		float ripple = 0.5 + 0.5 * sin(25.0 * log(r) - 4.7 * age + a * 2.7 + b * 0.81);
		float fast = 0.5 + 0.5 * cos(8.2 * r - 2.83 * age + c * 0.32);
		float grain = 0.17 + 0.83 * smoothstep(-0.22, 0.46, a + 0.6 * b + 0.52 * c + 0.26 * d);
		float ridge = bell((spiral - 0.057 * c) / 0.038) + 0.42 * bell((spiral - 0.29 - 0.15 * c) / 0.031);
		float bands = pow(ripple, 6.0) * (0.59 + fast) + 0.54 * bell((b + 0.26 * c - 0.21) * 26.0);
		float falloff = smoothstep(1.18, 1.91, r) * (1.0 - smoothstep(3.18, 12.98, r));
		float alpha = falloff * smoothstep(0.03, 1.5, depth) * smoothstep(0.014, 0.18, abs(denom));
		float knots = smoothstep(-0.21, 0.57, a + 0.83 * b);
		vec3 violet = mix(vec3(0.089, 0.215, 0.77), vec3(0.58, 0.086, 0.69), 0.52 + a);
		vec3 heat = mix(violet, vec3(1.0, 0.39, 0.13), smoothstep(0.42, 1.13, p.x / r - 0.31 * layer + b));
		vec3 color = heat * (0.12 + 0.54 * bands) + vec3(0.33, 0.51, 1.0) * ridge * (0.16 + knots);
		float focus = 0.6 * bell(spiral * 0.76) + 0.29 * bell(spiral * 0.32);
		light += color * (0.18 + 0.92 * grain) * alpha * (focus + 0.13 * bands) * (0.79 + 0.68 * d);
	}
	return light * (1.0 - smoothstep(34.0, 180.0, distance_to_core));
}

vec4 pulsar_sky(vec3 eye, vec3 ray) {
	vec3 offset = vec3(seed_offset(), seed * 0.074);
	float seconds = pulsar_path.x;
	float centre = -dot(eye, ray);
	vec3 tangent = eye + ray * centre;
	float impact = length(tangent);
	float inside = 1.0 - smoothstep(0.002, 0.042, camera_path.x);
	vec3 light = vec3(0.0);
	float transmission = 1.0;
	// Resolve the dust nearest the camera first. Layers are logarithmically
	// spaced to keep parallax visible all the way to the magnetic cavity.
	for (int i = 0; i < 6; i++) {
		float layer = float(i);
		float radius = 0.283 * exp(-0.946 * layer);
		float r = impact / radius;
		if (r >= 1.0) {
			continue;
		}
		float h = sqrt(1.0 - r * r);
		float near = centre / radius - h;
		float far = centre / radius + h;
		if (far <= 0.0) {
			continue;
		}
		vec3 point = tangent / radius;
		if (near > 0.0) {
			vec4 skin = wind_filament(point - ray * h, offset, layer, seconds, 1.0);
			float fade = smoothstep(0.0, 0.78, near) * smoothstep(0.08, 0.72, h);
			fade *= smoothstep(0.043, 0.27, r) * (1.0 - smoothstep(2.2, 8.1, near));
			light += skin.rgb * transmission * fade;
			transmission *= mix(1.0, skin.a, fade);
		}
		if (i == 0 || i == 2 || i == 4) {
			vec4 wall = wind_filament(point + ray * h, offset, layer, seconds, 0.0);
			float fade = smoothstep(0.05, 0.92, far) * smoothstep(0.08, 0.69, h);
			fade *= (1.0 - smoothstep(1.5, 3.7, far)) * (0.67 - 0.39 * inside);
			light += wall.rgb * transmission * fade;
			transmission *= mix(1.0, wall.a, fade);
		}
	}
	float sky = cloud_field(ray * 3.43 + offset);
	light += vec3(0.026, 0.068, 0.24) * sky * sky;
	if (binary_orbit.x < -17.0) {
		light += equatorial_wind(eye - primary_position() * stellar_radii.x, ray, offset) * (1.0 - smoothstep(-24.0, -17.0, binary_orbit.x));
	}
	return vec4(light, transmission);
}
