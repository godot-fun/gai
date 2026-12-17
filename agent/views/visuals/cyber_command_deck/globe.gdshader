shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "lens.gdshaderinc"
#include "atmosphere.gdshaderinc"
#include "orbit.gdshaderinc"
#include "echo.gdshaderinc"

// 2048 x 1024 equirectangular data packed from Natural Earth (public domain).
// R: 1:110m land, signed distance in a 20-texel band. G: 1:50m hillshade.
// B: artistic light clusters weighted by settlement size, not live data.
// https://www.naturalearthdata.com/downloads/110m-physical-vectors/110m-land/
// https://www.naturalearthdata.com/downloads/50m-raster-data/50m-shaded-relief/
// https://www.naturalearthdata.com/downloads/10m-cultural-vectors/10m-populated-places/
uniform sampler2D coast : filter_linear_mipmap, repeat_enable;
uniform mat3 orientation;
uniform vec2 view_span;
uniform float phase_wave;
uniform float reveal;
uniform float surface_scan;
uniform float rows;
uniform float closing;

// Both lights are point sources in the same camera space as the sphere.
varying vec3 amber_pilot;
varying vec3 blue_pilot;
varying vec3 amber_image;
varying vec3 blue_image;
varying float orbital_light;

void vertex() {
	amber_pilot = pilot_position(false);
	blue_pilot = pilot_position(true);
	amber_image = beacon_image(amber_pilot);
	blue_image = beacon_image(blue_pilot);
	orbital_light = smoothstep(0.56, 1.0, reveal);
	if (flyby) {
		orbital_light *= smoothstep(0.93, 3.25, elapsed);
	}
}

// A small circle on the sphere is a plane section. Test its signed
// distance instead of measuring a circle in flat screen coordinates.
vec3 return_light(vec2 p, float r) {
	vec3 ray = viewing_ray(p);
	vec3 point = shell_hit(ray, dot(ray.xy, ray.xy) * eye * eye, 1.0);
	vec3 light = vec3(0.0);
	for (int i = 0; i < wave_limit; i++) {
		vec4 data = wavefronts[i];
		if (data.w == 0.0) {
			continue;
		}
		float age = data.z;
		vec3 hue = data.w > 0.0 ? success_color : failure_color;
		// The socket flashes first. Let the much wider afterglow build
		// over several frames even if multiple results arrive together.
		hue *= smoothstep(0.0, 0.074, age);
		vec3 origin = wave_origin(data.xy);
		float theta = wave_angle(age);
		float delta = (dot(origin, point) - cos(theta)) / sin(theta);
		float core = bell(delta * min(131.0, radius_px * 0.66));
		float wake = bell((delta - 0.032) * 18.0) + 0.53 * bell((delta - 0.081) * 87.0);
		float coverage = (1.0 - smoothstep(0.02, 1.0, age)) * (1.0 - smoothstep(0.97, 1.01, r));
		float proximity = 1.0 - smoothstep(0.0, 0.36, age);
		float flash = bell(length(p - data.xy * 1.08) * 4.9) * proximity;
		light += hue * (0.57 * flash + coverage * (0.31 * core + 0.12 * wake));
		// A response also runs around the bezel in both directions.
		// Chord length avoids an angle seam at the leftmost socket.
		if (!flyby && r > 1.04 && r < 1.29) {
			float chord = length(p / r - data.xy);
			float lag = 1.56 * age * (1.69 - 0.69 * age) - chord;
			float pulse = bell(lag * 38.0) + 0.51 * bell((lag - 0.081) * 11.0);
			float ring = (r - 1.196) * radius_px;
			float width = clamp(radius_px / 217.0, 0.75, 2.36);
			float glow = 0.74 * hair(ring, 1.9 * width) + 0.39 * bell(ring / (4.7 * width));
			glow += 0.27 * bell((r - 1.126) * 46.0) * (0.5 + 0.5 * cos(atan(p.y, p.x) * 180.0));
			light += hue * (glow * pulse * (1.0 - age) + 0.34 * flash);
		}
	}
	return min(light, vec3(0.62));
}

float parallel(float coordinate, float distance_scale) {
	float d = abs(fract(coordinate + 0.5) - 0.5);
	return hair(d * distance_scale, 0.9);
}

#include "earth.gdshaderinc"

vec4 planet(vec2 p, float r, float d) {
	vec3 ray = viewing_ray(p);
	float impact = eye * eye * dot(ray.xy, ray.xy);
	float cover = 1.0 - smoothstep(-0.86, 0.86, d);
	vec3 light = vec3(0.0);
	if (cover > 0.0) {
		vec3 normal = normalize(shell_hit(ray, impact, 1.0));
		float facing = max(0.0, -dot(normal, ray));
		float mip = clamp(log2(201.0 / (radius_px * max(0.28, facing))), -1.0, 4.0);
		light = surface_radiance(normal, ray, p, mip);
		light *= cover;
	}
	float cloud_mip = max(0.0, log2(222.0 / (radius_px * sqrt(max(0.13, 1.03 - impact)))));
	vec4 bank = weather(ray, impact, cloud_mip);
	vec4 sky = atmosphere(ray, impact, cover);
	light = (bank.rgb + light * (1.0 - bank.a)) * (1.0 - 0.86 * sky.a);
	light += sky.rgb * (0.28 + 0.96 * metering.y) + airglow(p, r);
	if (light_theme) {
		vec4 ink = expose(light * 0.95);
		vec3 paper = mix(vec3(0.966, 0.985, 1.0), cold, 0.073);
		return ink + vec4(paper, 1.0) * (1.0 - ink.a) * cover;
	}
	vec3 color = film_response(light);
	float density = max(color.r, max(color.g, color.b));
	float silhouette = cover + bank.a * (1.0 - cover);
	return vec4(color + vec3(0.004, 0.011, 0.026) * cover * (1.0 - density), max(silhouette, density));
}

// An azimuth scale, interrupted sectors, and an illuminated scan head.
// Distances are evaluated in pixels so the fine marks survive window scaling.
vec3 instrument(vec2 p, float r, float angle) {
	float unit = clamp(radius_px / 222.0, 0.72, 2.36);
	float arc = angle / TAU;
	float interval = abs(fract(arc * 180.0 + 0.5) - 0.5);
	float major = step(0.98, cos(angle * 36.0));
	float ticks = hair(interval * TAU * r * radius_px / 180.0, unit * (0.88 + 0.24 * major));
	ticks *= smoothstep(1.110, 1.116, r) * (1.0 - smoothstep(1.13 + 0.027 * major, 1.136 + 0.027 * major, r));
	float band = hair((r - 1.085) * radius_px, 0.98 * unit);
	float broken = smoothstep(0.037, 0.049, abs(fract(arc * 8.0 + 0.5) - 0.5));
	float sector = smoothstep(-0.02, 0.06, sin(angle * 4.0 + elapsed * 0.42));
	float rail = (r - 1.196) * radius_px;
	float marker = hair(rail, 2.14 * unit) * sector * broken;
	float accent = smoothstep(0.88, 0.93, cos(angle * 4.0 - elapsed * 0.25 + 0.9));
	float scratches = smoothstep(0.12, 0.25, abs(fract(arc * 144.0 - elapsed * 0.36) - 0.5));
	float foil = accent * hair((r - 1.241) * radius_px, 2.1 * unit);
	vec3 light = beam * (band * 0.34 + ticks * (0.36 + 0.32 * major) + 0.37 * marker);
	light += cold * hair((r - 1.214) * radius_px, unit) * (0.23 + sector * 0.27);
	light += signal_color * (foil + accent * scratches * 0.55 * hair(rail, 1.8 * unit));
	vec3 glint = bounced_light(p, amber_image, blue_image) * orbital_light;
	light += glint * (0.94 * ticks + 0.53 * band + 0.65 * marker + 0.13 * bell(rail / (6.5 * unit)));

	// The swept light catches the raised graduations, then leaks through
	// the gaps. Keep the rotating head on the same bearing as pod echoes.
	float offset = fract((sweep - angle) / TAU + 0.25) * TAU - 0.25 * TAU;
	float scan = smoothstep(-0.024, 0.01, offset) * exp(-max(offset, 0.0) * 3.61);
	float radius = (r - 1.18) * radius_px / unit;
	float azimuth = offset * radius_px * 1.18 / unit;
	float head = length(vec2(radius, azimuth));
	light += beam * scan * (0.79 * ticks + 0.48 * marker + 0.66 * band + (0.16 + 0.12 * analysis) * bell((r - 1.113) * 13.0));
	light += beam * (0.59 * bell(head / 9.1) + 0.26 * bell(azimuth / 22.0) * bell(radius / 2.45));
	light += mix(beam, vec3(1.0), 0.72) * (bell(head / 2.51) + 0.41 * bell(azimuth / 1.12) * bell(radius / 15.0));
	return light;
}

void fragment() {
	vec2 p = (UV - 0.5) * view_span;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float d = (r - 1.0) * radius_px;
	vec4 result = vec4(0.0);
	if (r < 1.22) {
		result = planet(p, r, d);
	}
	if (!flyby && r > 1.0 && r < 1.48) {
		vec4 scale = expose(instrument(p, r, angle)) * smoothstep(0.32, 0.98, reveal);
		result += scale * (1.0 - result.a * 0.89);
	}
	if (wave_limit > 0 && r < 1.5) {
		vec4 ripple = expose(return_light(p, r)) * (light_theme ? 0.53 : 1.0);
		if (flyby) {
			ripple *= 0.36;
		}
		result.rgb += ripple.rgb - result.rgb * ripple.a * (light_theme ? 1.0 : 0.24);
		result.a += ripple.a * (1.0 - result.a);
	}
	if (orbital_light > 0.0) {
		vec4 trace = expose(orbital_guide(p, r)) * orbital_light;
		trace *= 0.44 + 0.56 * smoothstep(26.0, 100.0, radius_px);
		result.rgb += trace.rgb - result.rgb * trace.a * (light_theme ? 1.0 : 0.36);
		result.a += trace.a * (1.0 - result.a);
	}
	if (reveal > 0.46) {
		vec4 flare = expose(film_response(solar_glare(p) + lens_reflection(p))) * smoothstep(0.46, 0.84, reveal);
		result.rgb += flare.rgb * (1.0 - result.rgb);
		result.a += flare.a * (1.0 - result.a);
	}
	float y = p.y - surface_scan;
	float opacity = smoothstep(-0.07, 0.04, y);
	if (reveal < 0.98) {
		float edge = 1.0 - smoothstep(0.96, 1.38, r);
		float seed = hash21(vec2(floor(p.x * 154.0), 0.3));
		float spark = bell((y + 0.088 * seed) * 21.0) * seed * seed;
		float flash = (bell(y * 75.0) * 0.88 + 0.44 * bell(y * 13.0) + spark) * edge;
		result += expose(mix(beam, vec3(1.0), 0.4 * spark) * flash);
	}
	COLOR = result * opacity * (1.0 - closing) * COLOR.a;
}
