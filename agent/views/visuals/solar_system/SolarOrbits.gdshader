shader_type canvas_item;

// Screen-space overlay for the solar system: orbit rings plus the tool lock-on reticles.
// Every orbit is a circle lying in its own world plane; each pixel casts a ray, intersects that
// plane, and measures the radial error in screen pixels. The analytic coverage stays continuous
// below one pixel, where an antialiased polyline breaks into dots. Reticles use the same
// subpixel stroke, so a locked planet gets a crisp hairline bracket instead of a blurred sprite.

const int MAX_ORBITS = 8;
const int MAX_RETICLES = 8;

uniform vec3 camera_position = vec3(0.0, 6.4, 13.0);
uniform mat3 camera_basis = mat3(1.0);
// Inverse of the projection's diagonal: turns a normalized device coordinate into a view ray.
uniform vec2 ndc_scale = vec2(1.0, 1.0);
uniform vec4 line_color : source_color = vec4(0.45, 0.62, 1.0, 0.35);
// Stroke width in screen pixels; below 1 the coverage dims instead of breaking up.
uniform float line_width = 0.35;
uniform int orbit_count = 0;
uniform vec3 orbit_normals[MAX_ORBITS];
uniform float orbit_radii[MAX_ORBITS];
// Per-orbit screen bounding box in normalized window coordinates (xy = min, zw = max) for early out.
uniform vec4 orbit_bounds[MAX_ORBITS];
// xy = centre in normalized window coordinates, z = ring radius in pixels, w = opacity.
uniform vec4 reticles[MAX_RETICLES];
// RGB contains the tool colour. Signed remaining time selects success or failure.
uniform vec4 reticle_colors[MAX_RETICLES];
uniform int reticle_count = 0;
// Slow spin of the bracket set, in radians.
uniform float reticle_rotation = 0.0;

// Reticles are read as a lock-on, not as a hairline, so their stroke is a little heavier.
const float RETICLE_STROKE_SCALE = 1.8;

// Antialiased hairline coverage for a radial distance measured in screen pixels.
float stroke_coverage(float distance_pixels, float radius_pixels, float width_pixels) {
	return clamp(width_pixels * 0.5 + 0.5 - abs(distance_pixels - radius_pixels), 0.0, 1.0);
}

// Four bracket arcs plus four short radial ticks, rotated by the shader so the lock-on breathes.
float reticle_coverage(vec2 offset_pixels, float radius_pixels) {
	float distance_pixels = length(offset_pixels);
	float angle = degrees(atan(offset_pixels.y, offset_pixels.x) - reticle_rotation);
	float band = stroke_coverage(distance_pixels, radius_pixels, line_width * RETICLE_STROKE_SCALE);
	// Bracket arcs straddle the diagonals; the radial ticks sit on the axes, between them.
	float to_bracket = abs(mod(angle, 90.0) - 45.0);
	float brackets = 1.0 - smoothstep(23.0, 25.0, to_bracket);
	float perpendicular = radians(abs(mod(angle + 45.0, 90.0) - 45.0)) * distance_pixels;
	float tick_length = clamp(radius_pixels * 0.22, 4.0, 9.0);
	float inset = radius_pixels - distance_pixels;
	float ticks = (1.0 - smoothstep(0.35, 1.35, perpendicular))
			* smoothstep(0.75, 1.75, inset) * (1.0 - smoothstep(tick_length, tick_length + 1.0, inset));
	return max(band * brackets, ticks);
}

uniform float phases[MAX_ORBITS];
uniform vec4 solar_state; // elapsed, stream energy, flare, message wave
uniform float sun_radius;
uniform float sun_focus;
uniform float totality;
uniform float flight;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_coverage : repeat_disable, filter_linear;

// Use the ray's distance from the origin so the corona tracks the limb at every aspect ratio.
vec4 corona(vec3 ray) {
	if (dot(ray, camera_position) >= 0.0) {
		return vec4(0.0);
	}
	vec3 tangent = camera_position - ray * dot(ray, camera_position);
	float distance_to_sun = length(tangent) / sun_radius;
	float expansion = 1.0 - smoothstep(1.3, 2.9, length(camera_position) / sun_radius);
	float h = max(distance_to_sun - 1.0, 0.0) * (1.0 + expansion * 1.51);
	vec2 radial = (tangent * camera_basis).xy;
	float t = solar_state.x;
	float power = solar_state.y + solar_state.z * 0.65;
	float streamers = 0.0;
	float fire = 0.0;
	float plume = 0.0;
	if (h < 3.4 && distance_to_sun > 0.95) {
		// Directions in the Sun's own sky plane stay radial when the lens points
		// along the limb. Screen XY alone bends them sideways in a low pass.
		vec3 axis = normalize(camera_position);
		vec3 east = normalize(vec3(axis.z, 0.00001, -axis.x));
		vec2 dir = normalize(vec2(dot(ray, east), dot(ray, cross(axis, east))));
		// Bend the field lines with height. Two rates of radial advection keep fine
		// filaments moving outward through the larger, slowly rotating coronal streamers.
		vec2 sideways = vec2(-dir.y, dir.x);
		float wind = texture(turbulence, dir * 0.68 + vec2(t * 0.033 - 0.18 * h, 0.0)).r;
		vec2 field_dir = dir + sideways * (wind - 0.5) * log(1.0 + h) * 0.63;
		float wisps = texture(turbulence, field_dir * 3.7 + wind * 0.23 + h * 0.27 - 0.075 * t).r;
		float strands = texture(turbulence, field_dir * 9.1 + vec2(h * 0.72 - t * 0.32, wisps)).r;
		float field = wind * 0.68 + wisps * 0.55 + strands * 0.30;
		float envelope = 1.0 - smoothstep(1.7, 3.4, h);
		streamers = pow(max(field - 0.16, 0.0), 3.4) * exp(-h * (2.4 - 0.64 * power)) * envelope;
		fire = smoothstep(0.69, 1.02, field - h * (1.6 - power * 0.35));
		float knot = smoothstep(0.68, 0.94, wind + 0.24 * (wisps - 0.5));
		plume = knot * (0.28 + 1.5 * strands * strands) * exp(-h * 1.9) * envelope;
		// The solar close-up resolves individual streamers and thin spicules.
		// Keep the inner corona on a shorter exposure as the disc fills the frame.
		if (sun_focus > 0.0) {
			vec2 uv = field_dir * 34.0 + vec2(h * 3.1 - 0.72 * t, strands * 0.65);
			float fibrils = texture(turbulence, uv).r;
			float knots = smoothstep(0.36, 0.73, strands * 0.58 + fibrils * 0.55);
			streamers *= mix(1.0, (0.46 + knots * 1.21) * exp(-h * 2.7), sun_focus);
			plume *= mix(1.0, knots * exp(-h * 2.0), sun_focus);
			fire *= mix(1.0, 0.18 + 0.68 * fibrils, sun_focus);
			fire += 0.78 * knots * exp(-22.0 * h) * sun_focus;
		}
	}
	float core = exp(-h * (12.0 + 10.0 * sun_focus));
	// A thin horizontal optical flare blooms at the limb without bleaching the photosphere.
	float off_axis = abs(radial.y) / sun_radius;
	float streak = exp(-off_axis * 23.0 - h * 0.84) * (0.21 + 0.22 * power);
	float glow = (0.51 + power * 0.11) * exp(-h * (1.09 + sun_focus * 1.49)) + streak * (1.0 - 0.65 * sun_focus);
	float alpha = glow + 0.44 * core + 0.79 * streamers + 0.55 * fire + plume;
	vec3 tint = mix(vec3(1.0, 0.31, 0.073), vec3(1.0, 0.89, 0.48), clamp(core * 0.76 + fire * 0.64 + streamers * 0.44 + plume + streak, 0.0, 1.0));
	if (totality > 0.0) {
		// Expose the cooler electron corona as the last sliver disappears.
		// Broad helmet streamers fan out around a finer radial structure.
		vec2 direction = radial / max(length(radial), 0.0001);
		float fan = direction.x + 0.32 * direction.y;
		float belt = pow(abs(fan) * 0.93, 6.0);
		vec2 bent = direction + vec2(direction.y, -direction.x) * (0.18 * h * fan * direction.y);
		float brush = texture(turbulence, bent * 1.32 + vec2(t * 0.011, 0.19 * h)).r;
		float filaments = texture(turbulence, bent * 5.14 + vec2(h * 0.21, brush * 0.41)).r;
		float density = max(0.0, brush * 0.81 + filaments * 0.63 - 0.22);
		float rays = density * density * (0.73 + belt) * exp(-h * (2.87 - belt));
		float pearly = 0.65 * exp(-h * 4.7) + 0.58 * exp(-h * 15.0) + 0.07 * exp(-h);
		float threads = rays + streamers * 0.62 + plume * 0.37;
		float hydrogen = fire * 0.83 + 0.34 * exp(-h * 21.0);
		vec3 silver = mix(vec3(0.29, 0.49, 0.92), vec3(0.96, 0.98, 1.0), clamp(pearly + 0.47 * threads, 0.0, 1.0));
		silver = mix(silver, vec3(1.0, 0.17, 0.32), min(hydrogen, 0.92));
		tint = mix(tint, silver, totality);
		alpha = mix(alpha, pearly + threads + hydrogen, totality);
	}
	float front = smoothstep(0.0, 0.68, -dot(ray, camera_position) / sun_radius);
	return vec4(tint, min(alpha, 1.0) * front);
}

void fragment() {
	vec2 uv = UV;
	vec2 ndc = vec2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
	vec3 view_dir = vec3(ndc * ndc_scale, -1.0);
	vec3 ray_dir = normalize(camera_basis * view_dir);
	vec3 dx = dFdx(ray_dir);
	vec3 dy = dFdy(ray_dir);
	float range = length(camera_position);
	float coverage = 0.0;
	float trail = 0.0;
	float pulse = 0.0;
	for (int index = 0; index < MAX_ORBITS; index++) {
		if (index >= orbit_count || flight >= 0.86) {
			break;
		}
		vec4 bounds = orbit_bounds[index];
		if (uv.x < bounds.x || uv.y < bounds.y || uv.x > bounds.z || uv.y > bounds.w) {
			continue;
		}
		vec3 normal = orbit_normals[index];
		float denominator = dot(normal, ray_dir);
		if (abs(denominator) < 0.0001) {
			continue;
		}
		// Orbit planes pass through the system origin.
		float travel = -dot(normal, camera_position) / denominator;
		if (travel <= 0.0 || travel > range + orbit_radii[index] + 0.5) {
			continue;
		}
		vec3 hit = camera_position + ray_dir * travel;
		float radius = length(hit);
		float error_world = abs(radius - orbit_radii[index]);
		// Differentiate the intersection analytically. Adjacent pixels can lie
		// on opposite sides of the horizon when a camera clears the ecliptic.
		vec3 gradient = (hit - normal * (dot(hit, ray_dir) / denominator)) * (travel / max(0.001, radius));
		float pixel = length(vec2(dot(gradient, dx), dot(gradient, dy)));
		float error_pixels = error_world / max(pixel, 0.00001);
		coverage = max(coverage, stroke_coverage(error_pixels, 0.0, line_width) * mix(0.55, 1.0, smoothstep(-6.0, 4.0, hit.z)));
		if (error_pixels < 3.5) {
			if (solar_state.w < 1.0) {
				float separation = orbit_radii[index] - mix(sun_radius, 11.8, solar_state.w);
				pulse = max(pulse, exp(-separation * separation * 1.6 - error_pixels * error_pixels * 0.48));
			}
			float angle = atan(dot(hit, cross(normal, vec3(1.0, 0.0, 0.0))), hit.x);
			float lag = mod(phases[index] - angle, TAU);
			trail = max(trail, exp(-lag * 2.45) * (exp(-error_pixels * error_pixels * 0.88) + 0.24 * exp(-error_pixels * 0.62)));
		}
	}
	vec4 halo = corona(ray_dir);
	float stroke = min(1.0, line_color.a * coverage + trail * (0.64 + solar_state.y * 0.24));
	vec3 ink = mix(line_color.rgb, vec3(0.69, 0.86, 1.0), min(trail * 2.0, 0.86));
	ink = mix(ink, vec3(1.0, 0.72, 0.38), pulse);
	stroke = min(1.0, stroke + 0.48 * pulse);
	float instruments = 1.0 - smoothstep(0.0, 0.86, flight);
	stroke *= instruments;
	float out_alpha = halo.a + stroke * (1.0 - halo.a);
	vec3 out_color = mix(halo.rgb, ink, stroke * (1.0 - halo.a) / max(out_alpha, 0.0001));
	// Composite the tool indicators over the corona, including near conjunctions.
	for (int index = 0; index < MAX_RETICLES; index++) {
		if (index >= reticle_count || instruments <= 0.0) {
			break;
		}
		vec4 reticle = reticles[index];
		vec2 offset_pixels = (uv - reticle.xy) / SCREEN_PIXEL_SIZE;
		float r = length(offset_pixels);
		float result = reticle_colors[index].w;
		float remaining = abs(result);
		float expansion = result < 0.0 ? 0.72 : -0.41;
		float radius = reticle.z * (1.0 + expansion * (1.0 - remaining) * step(0.001, remaining));
		if (abs(r - radius + 3.0) > 7.0 || r < 0.001) {
			continue;
		}
		float ring_alpha = reticle_coverage(offset_pixels, radius) * reticle.w;
		if (remaining > 0.0) {
			// A completed lock closes to a solid circle. A failed lock splits and expands.
			float segments = result > 0.0 ? 1.0 : smoothstep(-0.6, 0.12, cos(atan(offset_pixels.y, offset_pixels.x) * 12.0));
			float light = stroke_coverage(r, radius, 1.35) + 0.35 * exp(-abs(r - radius));
			ring_alpha = max(ring_alpha, min(1.0, light) * segments * remaining);
		}
		ring_alpha *= instruments;
		float weight = ring_alpha / max(0.001, ring_alpha + out_alpha * (1.0 - ring_alpha));
		out_color = mix(out_color, reticle_colors[index].rgb, weight);
		out_alpha += ring_alpha * (1.0 - out_alpha);
	}
	if (out_alpha <= 0.002) {
		discard;
	}
	// The viewport is drawn next with the same fade. Preserve full occlusion inside opaque
	// bodies, while keeping partial coverage at the limb and through translucent ring gaps.
	float covered = texture(scene_coverage, uv).a;
	float visibility = (1.0 - covered) / max(0.001, 1.0 - covered * COLOR.a);
	COLOR *= vec4(out_color, out_alpha * visibility);
}
