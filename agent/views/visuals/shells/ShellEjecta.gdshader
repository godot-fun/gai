shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "ShellFrame.gdshaderinc"

uniform int wind_count;
uniform int tracer_start;
// Preserve angular size when the gas pass gains resolution.
uniform float particle_scale = 1.0;
uniform float failure_tint = 0.0;
varying vec3 radiance;
varying vec2 fragment_shape;

#include "PlasmaTracks.gdshaderinc"
#include "MergerTracks.gdshaderinc"
#include "PulsarTracks.gdshaderinc"

// Project condensations in the same coordinate system as the volume.
// The two opposed winds carry a spiral of ejecta away from the star.
void wind_particle(float id, vec2 uv, out vec2 vertex_position, out vec3 light) {
	float mass = hash_value(vec2(id, 1.0));
	float lane = hash_value(vec2(id, 2.0));
	float start = hash_value(vec2(id, 3.0));
	float age = fract(start + precession_phase * (2.0 + floor(5.0 * mass)));
	float side = mod(id, 2.0) < 1.0 ? -1.0 : 1.0;
	float aspect = render_size.x / render_size.y;
	float sweep = TAU * fract(precession_phase);
	vec2 view = vec2(cos(sweep), sin(sweep));
	float pulse = TAU * fract(phase);
	vec2 orbit = vec2(cos(pulse), sin(pulse));
	float radius = 0.025 + 0.79 * age;
	float azimuth = lane * TAU + 2.7 * age - sweep;
	float waist = (0.014 + radius * 0.37) * (0.6 + 0.4 * sin(azimuth * 3.0 + age * 5.0));
	vec3 q = vec3(radius, waist * cos(azimuth), waist * sin(azimuth)) * side;
	q.y += 0.055 * sin(8.0 * radius + orbit.y * 0.5) * side;
	// Separate motes occupy a fixed volume through which the lens travels.
	// Close grains broaden and fade before reaching the near plane.
	bool dust = id >= float(wind_count);
	if (dust) {
		float phi = TAU * start + 0.13 * view.y;
		float z = 2.0 * lane - 1.0;
		float circle = sqrt(max(0.0, 1.0 - z * z));
		q = vec3(cos(phi) * circle, sin(phi) * circle, z) * (0.077 + 0.83 * hash_value(vec2(id, 17.0)));
	}
	q.yz = rotate(q.yz, -0.46 * view.x);
	q.xz = rotate(q.xz, -inclination(view));
	q.xy = rotate(q.xy, -sky_rotation(aspect, orbit, view));
	vec3 local = camera_space(q - eye_position());
	vec2 pos = local.xy * vec2(1.0, -1.0);
	float depth = -local.z;
	float focal = render_size.y * focal_length(aspect);
	float pixels = focal / max(0.025, depth);
	float size = clamp(pixels * 0.00135, 0.67 * particle_scale, 3.1 * particle_scale) * (0.65 + 0.95 * mass * mass);
	float defocus = 1.0 - smoothstep(0.035, 0.22, depth);
	if (dust) {
		size = clamp(0.00056 * pixels, 0.52 * particle_scale, 2.2 * particle_scale) * (0.62 + mass) * (1.0 + 1.38 * defocus);
	}
	vec2 axis = pos / max(length(pos), 0.0001);
	vec2 perpendicular = vec2(-axis.y, axis.x);
	vec2 corner = (uv - 0.5) * 7.0 * size;
	vertex_position = render_size * 0.5 + camera_path.yz * vec2(1.0, -1.0) * render_size.y + pos * pixels + axis * corner.x * (dust ? 1.0 : 1.65) + perpendicular * corner.y;
	float opacity = smoothstep(0.02, 0.14, age) * (1.0 - smoothstep(0.51, 1.0, age));
	float spark = 0.45 + 0.55 * pow(0.5 + 0.5 * cos(pulse * 2.0 + lane * 58.0), 4.0);
	vec3 tint = mix(vec3(0.28, 0.79, 1.0), vec3(1.0, 0.51, 0.19), smoothstep(0.12, 0.58, age));
	if (dust) {
		opacity = 0.76 * (1.0 - 0.85 * defocus);
		tint = mix(vec3(0.52, 0.78, 1.0), vec3(1.0, 0.62, 0.29), start);
		spark = 0.65 + 0.27 * sin(pulse + lane * 30.0);
	}
	tint = mix(tint, vec3(1.0, 0.23, 0.18), failure_tint);
	opacity *= smoothstep(0.028, 0.13, depth) * (1.0 - near_surface());
	opacity *= 1.0 - 0.96 * pulse_window(blast_age, vec4(-2.87, -0.33, 4.9, 8.0));
	opacity *= 1.0 - pulsar_window();
	light = tint * opacity * spark * (0.08 + 0.75 * pow(mass, 5.0)) * max(0.24, 0.73 + q.z);
}

void vertex() {
	vec2 position;
	vec3 light;
	vec2 shape = vec2(0.0);
	if (INSTANCE_ID < tracer_start) {
		wind_particle(float(INSTANCE_ID), UV, position, light);
	} else if (binary_orbit.x > tracer_turnover(float(INSTANCE_ID - tracer_start))) {
		merger_track(float(INSTANCE_ID - tracer_start), UV, position, light, shape);
	} else if (pulsar_path.x > 0.0) {
		pulsar_track(float(INSTANCE_ID - tracer_start), UV, position, light);
	} else {
		plasma_track(float(INSTANCE_ID - tracer_start), UV, position, light, shape);
	}
	VERTEX = position;
	radiance = light;
	fragment_shape = shape;
}

void fragment() {
	vec2 d = (UV - 0.5) * 7.0;
	float r2 = dot(d, d);
	// Sparks only add light. Dense knots also obscure the gas behind
	// them, with the brightest rim on the leading side of the bow.
	vec3 spark = radiance * (exp(-1.55 * r2) + 0.11 * exp(-0.32 * r2));
	float opacity = 0.0;
	if (fragment_shape.x < 0.0) {
		float trail = exp(-abs(d.x - 0.47) * 1.41 - d.y * d.y * 1.72);
		trail *= 1.0 - smoothstep(0.47, 0.94, d.x);
		spark = mix(spark, radiance * trail * 1.32, -fragment_shape.x);
	} else if (fragment_shape.x > 0.0) {
		float angle = fragment_shape.y;
		float tail = max(0.0, 0.67 - d.x);
		float y = d.y + 0.084 * tail * sin(3.9 * d.x + angle);
		float noise = 0.15 * sin(9.0 * y + 4.1 * d.x - angle) + 0.12 * cos(11.2 * d.x + 6.7 * y + angle);
		float radius = length(vec2((d.x - 0.41) * 1.67, y)) + noise;
		float bow = exp(-abs(radius - 0.71) * 4.7) * smoothstep(0.07, 0.96, d.x);
		float trail = exp(-0.95 * tail - abs(y + noise) * 2.52) * (1.0 - smoothstep(0.24, 0.72, d.x));
		trail *= 1.0 - smoothstep(2.9, 4.1, tail);
		float ash = 1.0 - smoothstep(0.31, 0.84, radius);
		opacity = fragment_shape.x * (0.84 * ash + 0.19 * trail);
		vec3 flame = vec3(1.0, 0.31, 0.033) * (trail + bow * 0.48) + radiance * (bow * 1.37 + trail);
		spark = mix(spark, flame + vec3(0.18, 0.017, 0.002) * ash, fragment_shape.x);
	}
	COLOR = vec4(spark, opacity);
}
