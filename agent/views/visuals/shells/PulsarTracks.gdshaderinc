#include "PulsarFrame.gdshaderinc"

// Reuse the coronal tracer buffer on the second approach. Positions are
// in stellar radii. Project velocity as well as position, so hot knots
// broaden and streak along their flight direction at a close crossing.
void pulsar_track(float id, vec2 uv, out vec2 vertex_position, out vec3 light) {
	vertex_position = vec2(-10.0);
	light = vec3(0.0);
	float time = pulsar_path.x;
	float fade = pulsar_window() * (1.0 - smoothstep(-0.67, 0.0, binary_orbit.x - tracer_turnover(id)));
	if (fade <= 0.0) {
		return;
	}
	float kind = hash_value(vec2(id, 67.0));
	float mass = hash_value(vec2(id, 81.0));
	float start = hash_value(vec2(id, 47.0));
	vec3 u = vec3(hash_value(vec2(id, 39.0)), hash_value(vec2(id, 35.0)), hash_value(vec2(id, 41.0)));
	float rate = 0.21 + 0.33 * mass;
	float progress = fract(start + time * rate);
	vec3 eye = eye_position() / stellar_radii.x;
	vec3 across = normalize(cross(magnetic_axis, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(magnetic_axis, across);
	vec3 p;
	vec3 v;
	vec3 hue;
	float stretch;
	if (kind < 0.29) {
		// Follow the same tilted dipole meridians as the luminous loops.
		float index = floor(u.x * float(DIPOLE_ARCS));
		vec3 arc = dipole_arc(index);
		float azimuth = arc.z + 0.035 * (u.y - 0.5);
		vec3 radial = across * cos(azimuth) + up * sin(azimuth);
		float root = asin(inversesqrt(arc.y));
		float angle = mix(root, PI - root, progress);
		float wave = dipole_wave(index, cos(angle), arc.x);
		float radius = dipole_radius(index, arc.y, sin(angle), wave) + (u.z - 0.5) * 0.041;
		vec3 direction = magnetic_axis * cos(angle) + radial * sin(angle);
		p = radius * direction;
		v = direction * (arc.y * sin(2.0 * angle)) + radius * (radial * cos(angle) - magnetic_axis * sin(angle));
		hue = mix(vec3(0.31, 0.71, 1.0), vec3(0.75, 0.24, 1.0), arc.x);
		stretch = 1.8;
	} else if (kind < 0.56) {
		float layer = floor(u.y * 3.0) - 1.0;
		vec3 tilt = wind_normal(layer);
		float radius = 1.8 + 6.4 * progress * progress + 0.75 * u.z;
		float angle = TAU * u.x + wind_longitude(radius, layer);
		vec2 radial = vec2(cos(angle), sin(angle));
		float height = 0.092 * layer * length(tilt) - dot(tilt.xz, radial) * radius;
		p = vec3(radial.x * radius, height + 0.14 * (fract(3.0 * u.y) - 0.5), radial.y * radius);
		float drift = 12.8 * progress * rate / radius;
		v = p * drift + vec3(-p.z, 0.0, p.x) * (1.61 * drift - 0.51);
		v.y = -dot(tilt.xz, v.xz);
		hue = mix(vec3(0.305, 0.53, 1.0), vec3(1.0, 0.46, 0.17), smoothstep(0.16, 1.16, radial.x + 0.27 * u.z));
		stretch = 2.3;
	} else if (kind < 0.77) {
		progress = fract(start + time * (0.57 + 0.98 * mass));
		float radius = exp(4.46 * progress);
		float angle = TAU * u.x + jet_longitude(log(radius));
		float side = u.y > 0.5 ? 1.0 : -1.0;
		vec3 radial = side * across * cos(angle) + up * sin(angle);
		v = magnetic_axis * side + radial * (0.039 + 0.152 * u.z);
		p = radius * v;
		hue = mix(vec3(0.086, 0.51, 1.0), vec3(0.59, 0.91, 1.0), mass);
		stretch = 3.6;
	} else {
		// Loose ash occupies the full depth of the cavity, not a screen layer.
		float phi = TAU * u.x;
		float latitude = 2.0 * u.y - 1.0;
		float ring = sqrt(max(0.0, 1.0 - latitude * latitude));
		v = vec3(cos(phi) * ring, latitude, sin(phi) * ring);
		p = v * exp(1.8 + 5.9 * u.z + 0.013 * time);
		float lit = pow(abs(dot(v, magnetic_axis)), 75.0);
		hue = mix(vec3(0.29, 0.37, 0.74), vec3(1.0, 0.63, 0.45), start);
		hue += vec3(0.22, 0.65, 0.96) * lit;
		stretch = 1.18;
	}
	vec3 local = camera_space(p + primary_position() - eye);
	float depth = -local.z;
	if (depth < 0.09) {
		return;
	}
	float focal = focal_length(render_size.x / render_size.y);
	vec2 projected = local.xy / depth;
	vec2 centre = (camera_path.yz + projected * focal) * vec2(1.0, -1.0);
	vec3 drift = camera_space(v);
	vec2 tangent = (drift.xy + projected * drift.z) * vec2(1.0, -1.0);
	vec2 axis = tangent / max(0.000001, length(tangent));
	vec2 crosswise = vec2(-axis.y, axis.x);
	float defocus = 1.0 - smoothstep(0.09, 1.74, depth);
	float size = particle_scale * (0.39 + 0.62 * mass) * (1.0 + 2.1 * defocus);
	vec2 pixel = (uv - 0.5) * 7.0 * size;
	vertex_position = render_size * 0.5 + centre * render_size.y + axis * pixel.x * stretch + crosswise * pixel.y;
	float opacity = pulse_window(progress, vec4(0.0, 0.13, 0.77, 1.0)) * smoothstep(0.09, 0.92, depth);
	opacity *= kind < 0.77 ? 1.0 - smoothstep(12.0, 50.0, depth) : 1.0;
	light = hue * fade * opacity * (0.039 + 0.64 * pow(mass, 5.0));
}
