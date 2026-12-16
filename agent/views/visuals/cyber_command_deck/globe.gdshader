shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "atmosphere.gdshaderinc"
#include "lens.gdshaderinc"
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
uniform float phase_wave;
uniform float reveal;
uniform float surface_scan;
uniform float rows;
uniform float closing;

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
		vec3 origin = wave_origin(data.xy);
		float theta = wave_angle(age);
		float delta = (dot(origin, point) - cos(theta)) / sin(theta);
		float core = bell(delta * min(131.0, radius_px * 0.66));
		float wake = bell((delta - 0.032) * 18.0) + 0.53 * bell((delta - 0.081) * 87.0);
		float coverage = (1.0 - smoothstep(0.02, 1.0, age)) * (1.0 - smoothstep(0.97, 1.01, r));
		float proximity = 1.0 - smoothstep(0.0, 0.36, age);
		float flash = bell(length(p - data.xy * 1.08) * 4.9) * proximity;
		light += hue * (0.57 * flash + coverage * (0.36 * core + 0.14 * wake));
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
	vec4 sky = atmosphere(ray, impact);
	float first_light = flyby ? smoothstep(0.05, 1.98, elapsed) : smoothstep(0.54, 1.68, elapsed);
	float solar_gain = 0.12 + 0.88 * first_light;
	float cover = 1.0 - smoothstep(-0.86, 0.86, d);
	vec3 light = vec3(0.0);
	if (cover > 0.0) {
		vec3 normal = normalize(shell_hit(ray, impact, 1.0));
		float facing = max(0.0, -dot(normal, ray));
		float mip = clamp(log2(201.0 / (radius_px * max(0.28, facing))), -1.0, 4.0);
		light = surface_radiance(normal, ray, p, mip);
		light = weather(light, ray, impact, max(0.0, mip));
		light *= (1.0 - 0.72 * sky.a) * cover;
	}
	light += sky.rgb * solar_gain;
	vec2 sun_pos = normalize(key_light.xy) * vec2(1.0, -1.0);
	float alignment = dot(p / max(r, 0.001), sun_pos);
	float sunlit = smoothstep(-0.07, 0.99, alignment);
	float arc = bell((alignment - 1.0) * 19.0);
	float star = bell(length(p - sun_pos) * 8.2);
	float rim = exp(-abs(1.0 - r) * 32.0);
	float edge = hair(d - 0.16, 1.5);
	vec3 blue = mix(cold, beam, 0.22 + 0.47 * sunlit);
	vec3 silver = mix(beam, vec3(1.0), 0.74);
	light += blue * (0.12 + 0.56 * sunlit) * rim * solar_gain;
	light += mix(blue, silver, sunlit) * edge * (0.42 + 0.53 * sunlit) * solar_gain;
	light += (mix(silver, sun_color(), 0.54) * (0.77 * rim + 0.48 * edge) + beam * bell((1.0 - r) * 10.9) * 0.19) * arc * solar_gain;
	vec3 sunrise = sun_color();
	light += sunrise * star * (0.46 + 0.35 * energy) * solar_gain * (1.0 - smoothstep(1.04, 1.19, r));
	light += vec3(1.0, 0.42, 0.12) * (1.0 - first_light) * arc * (rim * 0.77 + 0.81 * edge);
	if (light_theme) {
		vec4 ink = expose(light * 0.95);
		vec3 paper = mix(vec3(0.966, 0.985, 1.0), cold, 0.073);
		return ink + vec4(paper, 1.0) * (1.0 - ink.a) * cover;
	}
	vec3 color = film_response(light);
	float density = max(color.r, max(color.g, color.b));
	return vec4(color + vec3(0.004, 0.011, 0.026) * cover * (1.0 - density), max(cover, density));
}

// An azimuth scale, interrupted sectors, and an illuminated scan head.
// Distances are evaluated in pixels so the fine marks survive window scaling.
vec3 instrument(vec2 p, float r, float angle) {
	float u = angle / TAU;
	float tick = abs(fract(u * 180.0 + 0.5) - 0.5);
	float big = step(0.98, cos(angle * 36.0));
	float ticks = hair(tick * TAU * r * radius_px / 180.0, 1.0);
	ticks *= smoothstep(1.110, 1.116, r) * (1.0 - smoothstep(1.13 + 0.027 * big, 1.136 + 0.027 * big, r));
	float s = fract((sweep - angle) / TAU) * TAU;
	float scan = exp(-s * 3.8);
	float band = hair((r - 1.085) * radius_px, 1.0);
	float broken = smoothstep(0.0, 0.012, abs(fract(u * 8.0 + 0.5) - 0.5) - 0.045);
	float sector = smoothstep(-0.02, 0.06, sin(angle * 4.0 + elapsed * 0.42));
	float marker = hair((r - 1.196) * radius_px, 2.6) * sector * broken;
	float accent = smoothstep(0.88, 0.93, cos(angle * 4.0 - elapsed * 0.25 + 0.9));
	vec3 light = beam * (band * 0.36 + ticks * (0.36 + 0.42 * big) + marker * 0.48);
	light += cold * hair((r - 1.21) * radius_px, 1.0) * (0.22 + sector * 0.3);
	light += signal_color * hair((r - 1.241) * radius_px, 2.2) * accent;
	light += beam * scan * smoothstep(0.94, 1.04, r) * (1.0 - smoothstep(1.22, 1.25, r)) * (0.3 + 0.2 * analysis);
	float beam_r = length(p - vec2(cos(sweep), sin(sweep)) * 1.18) * radius_px;
	light += mix(beam, vec3(1.0), 0.50) * (bell(beam_r / 3.6) + bell(beam_r / 13.0) * 0.5);
	return light;
}

void fragment() {
	vec2 p = (UV - 0.5) * 3.5;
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
	if (reveal > 0.56) {
		vec4 trace = expose(orbital_guide(p, r)) * smoothstep(0.56, 1.0, reveal);
		trace *= 0.44 + 0.56 * smoothstep(26.0, 100.0, radius_px);
		if (flyby) {
			trace *= smoothstep(0.93, 3.25, elapsed);
		}
		result.rgb += trace.rgb - result.rgb * trace.a * (light_theme ? 1.0 : 0.36);
		result.a += trace.a * (1.0 - result.a);
	}
	if (reveal > 0.46) {
		vec4 flare = expose(solar_glare(p) + lens_reflection(p)) * smoothstep(0.46, 0.84, reveal);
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
