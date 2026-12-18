shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "particle.gdshaderinc"
#include "orbit_plane.gdshaderinc"
#include "echo.gdshaderinc"

uniform int particle_count;
uniform vec2 metering;
uniform float whole_radius;
uniform float reveal;
uniform float closing;

varying vec3 tint;
varying float brightness;
varying float defocus;
varying float star;
varying vec3 optics;

// Dust shed by the pilot trails behind it in thin twisting filaments.
// A particle ages, drifts away from the guide and fades before it respawns.
vec3 wake_point(float age, vec3 seed, float t, bool companion) {
	// Two filaments drift apart on the first turn and shed a handful
	// of slower, tumbling grains into the wide wake.
	float scatter = smoothstep(0.62, 0.91, seed.x);
	float slope = mix(0.88 + 0.17 * seed.y, 1.0 - 0.51 * seed.y, scatter);
	float offset = (0.25 + 1.17 * age * slope) * age;
	float plume = step(0.5, seed.z) * PI;
	float roll = plume + 12.5 * age + 0.81 * (orbit_clock + t) + 0.71 * seed.y;
	float width = 0.014 * smoothstep(0.0, 0.12, age) + 0.084 * age + 0.089 * age * age;
	width *= 0.69 + 1.23 * scatter;
	if (companion) {
		width *= 0.75;
		offset *= 1.35;
	}
	vec4 plane = flight_plane(companion, orbit_clock + t);
	float distance = plane.z + width * (0.72 * cos(roll) + 0.23 * (seed.y - 0.5));
	float pitch = plane.y + width * (0.66 * sin(roll) + 0.38 * (fract(2.0 * seed.z) - 0.5));
	vec3 point = orbit_position(plane.w - offset, plane.x, pitch, distance);
	return point + eddy(point, orbit_clock + t) * (0.13 * width);
}

// Inclination and angular speed vary with radius. The envelope undulates in
// depth so the particles briefly cross focus on each pass around the globe.
vec3 drifting_orbit(float group, vec3 seed, float t) {
	float axis = group < 1.0 ? -0.45 : (group < 2.0 ? 0.33 : -0.95);
	float orbit = 1.16 + 0.46 * seed.y * seed.y + 0.29 * seed.z * seed.z;
	float clock = orbit_clock + t;
	float velocity = (0.79 + 0.17 * seed.z) / (orbit * sqrt(orbit));
	float a = TAU * seed.x + clock * velocity + orbit_view.z;
	float pitch = 0.155 + 0.28 * seed.z + 0.076 * sin(3.0 * a - clock * 0.43);
	float tilt = axis + 0.14 * sin(0.29 * clock + group * 2.5) + 0.22 * (seed.y - 0.5);
	vec3 point = orbit_position(a, tilt + orbit_view.x, pitch + orbit_view.y, orbit);
	return point + (0.018 + 0.039 * seed.z) * eddy(point, clock);
}

// Suspended grains pass through the focal plane at different speeds.
// This population is separate from both the orbiting and returning dust.
vec3 drifting_grain(vec3 seed, float time) {
	float angle = TAU * seed.x + time * (0.038 + 0.103 * seed.z);
	float z = 2.61 * sin(16.0 * seed.y + time * 0.134);
	float r = 1.0 + 1.57 * seed.z;
	vec3 q = vec3(cos(angle) * r, sin(angle) * r * 0.82, z);
	return q + 0.065 * eddy(q, time * 0.42);
}

// A geodesic ripple becomes a spray of sparks above the returning socket.
// Convert its screen bearing to the same tangent circle as the surface wave.
vec3 return_point(vec4 wave, vec3 seed, float t) {
	vec3 start = wave_origin(wave.xy);
	vec3 east = vec3(-wave.y, -wave.x, 0.0);
	vec3 tangent = east * cos(seed.x * TAU) + cross(start, east) * sin(seed.x * TAU);
	float age = max(0.0, wave.z + t - 0.24 * seed.y);
	float angle = wave_angle(age);
	float height = 1.003 + sin(age * PI) * (0.018 + 0.15 * seed.z * seed.z);
	return height * (start * cos(angle) + tangent * sin(angle));
}

void vertex() {
	float i = float(INSTANCE_ID);
	float group = (i + 0.5) / float(particle_count);
	vec3 seed = vec3(hash21(vec2(i, 7.45)), hash21(vec2(i, 13.81)), hash21(vec2(i, 2.77)));
	float mass = hash21(vec2(10.91, i));
	float power = 0.0;
	float size = 1.0;
	vec3 q = vec3(0.0);
	vec3 previous = vec3(0.0);
	vec3 pigment = mix(cold, beam, seed.z);
	float glow = 0.0;
	// The last two quads carry the highlights, in front of the dust.
	// This limits the optical kernel to its small screen-space footprint.
	star = 0.0;
	optics = vec3(0.0);
	bool pilot = INSTANCE_ID >= particle_count - 2;
	if (pilot) {
		bool companion = INSTANCE_ID == particle_count - 1;
		star = companion ? 0.82 : 1.0;
		q = pilot_position(companion);
		previous = wake_point(0.0, vec3(0.5), -SHUTTER, companion);
		power = companion ? 0.89 : 1.0;
		pigment = companion ? beam : signal_color;
	} else if (group < 0.30) {
		// Across the ascending node a cooler trail turns onto the near
		// hemisphere as the main pilot passes behind the Earth.
		bool companion = group >= 0.20;
		float speed = 0.38 + 0.16 * seed.x;
		float age = fract(mass + orbit_clock * speed);
		q = wake_point(age, seed, 0.0, companion);
		previous = wake_point(max(0.0, age - SHUTTER * speed), seed, -SHUTTER, companion);
		power = smoothstep(0.0, 0.093, age) * (1.0 - smoothstep(0.18, 0.95, age));
		power *= (0.19 + 0.61 * seed.z) * (0.79 + 0.21 * energy);
		size = 0.49 + 0.34 * seed.x;
		pigment = mix(signal_color, vec3(1.0), pow(1.0 - age, 2.0) * 0.89);
		if (companion) {
			float flare = bell(age * 7.3);
			power *= 0.86 + 0.31 * flare;
			power += smoothstep(0.0, 0.034, age) * flare * 0.21;
			size *= 0.89 + 0.09 * flare;
			pigment = mix(mix(cold, beam, seed.x), vec3(1.0), 0.82 * flare);
		}
	} else if (group < 0.65) {
		float lane = floor((group - 0.30) * (3.0 / 0.35));
		q = drifting_orbit(lane, seed, 0.0);
		previous = drifting_orbit(lane, seed, -SHUTTER);
		float flash = 0.5 + 0.5 * sin(1.92 * orbit_clock + 32.0 * seed.x + 4.4 * seed.y);
		power = (0.16 + 0.84 * mass * mass) * (0.18 + 0.87 * pow(flash, 3.0));
		// Grains in the path of an approaching pilot catch its light.
		vec3 head = pilot_position(seed.z > 0.51);
		float spark = bell(length(head - q) * 3.35);
		power += 0.74 * spark;
		size = 0.54 + 0.56 * mass + 0.52 * spark;
		pigment = mix(pigment, seed.z > 0.51 ? beam : signal_color, spark);
		pigment = mix(pigment, signal_color, step(0.89, seed.z));
	} else if (group < 0.84) {
		q = drifting_grain(seed, orbit_clock);
		previous = drifting_grain(seed, orbit_clock - SHUTTER);
		glow = smoothstep(0.53, 2.13, q.z);
		float cycle = 0.5 + 0.5 * cos(35.0 * seed.y + orbit_clock * 0.71);
		power = (0.13 + 0.31 * mass) * (0.24 + 0.76 * cycle);
		size = 0.63 + 0.48 * seed.y + (1.3 + 1.27 * glow) * glow * mass * mass;
		if (mass > 0.86) {
			pigment = signal_color;
		}
	} else if (wave_limit > 0) {
		vec4 wave = wavefronts[INSTANCE_ID % 8];
		if (wave.w != 0.0) {
			q = return_point(wave, seed, 0.0);
			previous = return_point(wave, seed, -SHUTTER);
			float age = wave.z - 0.24 * seed.y;
			power = smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(0.09, 0.73, age));
			power *= 0.31 + 0.67 * mass;
			size = 0.60 + 0.67 * mass;
			pigment = mix(wave.w > 0.0 ? success_color : failure_color, vec3(1.0), 0.35 * seed.z);
		}
	}
	vec2 p = project_point(q);
	float r = length(p);
	float fade = pilot && !flyby ? smoothstep(0.93, 1.0, closing) : smoothstep(0.0, 0.79, closing);
	float gate = smoothstep(0.53, 0.94, reveal) * (1.0 - fade);
	gate *= 1.0 - smoothstep(2.11, 3.08, r);
	gate *= 1.0 - smoothstep(1.16, 1.94, abs(p.y));
	gate *= globe_visibility(q, p, radius_px * (pilot ? 0.28 : 1.0));
	if (group > 0.30 && group < 0.84) {
		gate *= 0.13 + 0.87 * smoothstep(0.69, 1.11, r);
	}
	if (flyby && (pilot || group < 0.65)) {
		gate *= smoothstep(0.93, 3.25, elapsed);
	}
	float focal = clamp(eye / max(eye - q.z, 0.1), 0.58, 2.25);
	float detail = smoothstep(30.0, 116.0, whole_radius);
	float aperture = clamp(whole_radius / 205.0, 0.42, 2.2);
	float width = size * aperture * focal;
	gate *= 0.38 + 0.62 * detail;
	float focus = clamp(abs(1.0 - focal) * 0.96 + glow * 0.52, 0.0, 1.0);
	vec2 motion = (p - project_point(previous)) * radius_px;
	float stretch;
	VERTEX = p * radius_px + swept_quad(UV, motion, width * 6.4, 9.6 * aperture, stretch);
	if (gate * power < 0.008) {
		VERTEX = vec2(0.0);
	}
	float sun = sun_visibility(q);
	float glint = smoothstep(-0.13, 1.51, dot(key_light, q));
	float phase = sun * glint * (0.59 + 0.41 * metering.y);
	vec3 irradiance = mix(vec3(1.0, 0.48, 0.17), vec3(1.0, 0.96, 0.86), metering.y);
	tint = mix(pigment, irradiance, light_theme ? 0.0 : 0.53 * mass * phase);
	float light = (0.43 + 0.52 * sun + 0.42 * phase) * metering.x;
	float blur = inversesqrt(1.0 + 0.085 * stretch / width);
	brightness = min(1.0, gate * power * light * blur) * COLOR.a * (light_theme ? 0.47 : 1.0);
	if (pilot) {
		float limb = bell((r - 1.0) * 9.6);
		float gleam = 0.61 * limb + 0.31 * phase + 0.42 * smoothstep(0.45, 1.55, q.z);
		float lens = clamp(whole_radius / 220.0, 0.38, 2.76) * star * (0.89 + 0.22 * gleam);
		optics = vec3(motion / max(length(motion), 0.0001), gleam);
		VERTEX = p * radius_px + (UV - 0.5) * vec2(216.0, 112.0) * lens;
		brightness = gate * power * COLOR.a * (light_theme ? 0.52 : 1.0);
		tint = pigment;
	}
	defocus = focus;
}

void fragment() {
	vec3 light;
	if (star > 0.0) {
		vec2 lens = (UV - 0.5) * vec2(216.0, 112.0);
		float d = length(lens);
		float angle = atan(lens.y, lens.x);
		vec3 white = mix(tint, vec3(1.0), light_theme ? 0.0 : 0.87);
		// The shutter follows the tangent. Diffraction and dispersion stay
		// aligned with the lens as the orbit turns through the frame.
		float x = dot(lens, optics.xy);
		float y = dot(lens, vec2(-optics.y, optics.x));
		float shutter = bell((x + 3.8) / 8.7) * bell(y / 1.61);
		float spikes = pow(abs(cos(5.0 * angle + 0.24)), 41.0) * bell(d / 14.5);
		float line = (bell(lens.y / 0.77) + 0.17 * bell(lens.y / 3.6)) * bell(lens.x / 42.0);
		float scatter = bell((lens.y - 1.65) / 1.4) * bell((abs(lens.x) - 38.0) / 16.0);
		light = white * (1.89 * bell(d / 2.65) + 0.68 * shutter + 0.48 * spikes);
		light += tint * (0.73 * bell(d / 6.2) + 0.23 * bell(d / 15.0) + 0.065 * bell(d / 27.0));
		light += (mix(tint, white, 0.36) * line + cold * scatter * 0.26) * (0.36 + 0.50 * optics.z);
	} else {
		float d = length(UV - 0.5);
		float core = bell(d * (9.7 - 4.8 * defocus));
		float halo = bell(d * 4.8);
		float aperture = smoothstep(0.48, 1.0, defocus);
		float disc = 1.0 - smoothstep(0.17, 0.33, d);
		float ring = bell((d - 0.245) * 28.0);
		float kernel = mix(core + 0.23 * halo, 0.29 * disc + 0.11 * ring + 0.17 * halo, aperture);
		light = tint * kernel * (1.22 - 0.59 * defocus);
	}
	COLOR = expose(light) * brightness;
}
