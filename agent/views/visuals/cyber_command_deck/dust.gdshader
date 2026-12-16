shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "orbit_plane.gdshaderinc"
#include "echo.gdshaderinc"

uniform int particle_count;
uniform float whole_radius;
uniform float reveal;
uniform float closing;

varying vec3 tint;
varying float brightness;
varying float defocus;
varying float star;

const float SHUTTER = 0.013;

// Dust shed by the pilot trails behind it in thin twisting filaments.
// A particle ages, drifts away from the guide and fades before it respawns.
vec3 wake_point(float age, vec3 seed, float t, bool companion) {
	float slope = 1.0 - 0.64 * seed.x;
	float offset = (0.024 + 1.15 * age * slope) * age;
	float roll = seed.z * 12.57 + 15.7 * age + t * 1.82;
	float width = 0.008 * smoothstep(0.0, 0.04, age) + 0.056 * age + 0.092 * age * age;
	if (companion) {
		width *= 0.75;
		offset *= 1.35;
	}
	float distance = (companion ? 1.315 : GUIDE_RADIUS) + width * (0.49 * cos(roll) + seed.y - 0.5);
	float pitch = (companion ? 0.36 : guide_pitch()) + width * (0.43 * sin(roll) + seed.z - 0.5);
	float tilt = companion ? 0.52 + 0.087 * sin(0.25 * orbit_clock) : guide_tilt();
	float phase = pilot_angle() + t * PILOT_SPEED + (companion ? PI : 0.0);
	return orbit_position(phase - offset, tilt, pitch, distance);
}

// Inclination and angular speed vary with radius. The envelope undulates in
// depth so the particles briefly cross focus on each pass around the globe.
vec3 drifting_orbit(float group, vec3 seed, float t) {
	float axis = group < 1.0 ? -0.45 : (group < 2.0 ? 0.33 : -0.95);
	float orbit = 1.13 + 0.56 * seed.y + 0.34 * seed.z * seed.z;
	float clock = orbit_clock + t;
	float velocity = (0.79 + 0.17 * seed.z) / (orbit * sqrt(orbit));
	float a = TAU * seed.x + clock * velocity;
	float pitch = 0.155 + 0.28 * seed.z + 0.076 * sin(3.0 * a - clock * 0.43);
	float tilt = axis + 0.13 * sin(0.29 * clock + group * 2.5) + 0.31 * (seed.y - 0.5);
	return orbit_position(a, tilt, pitch, orbit);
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
	bool pilot = INSTANCE_ID >= particle_count - 2;
	if (pilot) {
		bool companion = INSTANCE_ID == particle_count - 1;
		star = companion ? 0.82 : 1.0;
		q = wake_point(0.0, vec3(0.5), 0.0, companion);
		previous = q;
		power = companion ? 0.89 : 1.0;
		pigment = companion ? beam : signal_color;
	} else if (group < 0.30) {
		// Across the ascending node a cooler trail turns onto the near
		// hemisphere as the main pilot passes behind the Earth.
		bool companion = group >= 0.20;
		float speed = 0.38 + 0.16 * seed.x;
		float age = fract(mass + orbit_clock * speed);
		q = wake_point(age, seed, 0.0, companion);
		previous = wake_point(age - SHUTTER * speed, seed, -SHUTTER, companion);
		power = smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.25, 1.0, age));
		power *= (0.26 + 0.69 * seed.z) * (0.74 + 0.26 * energy);
		size = 0.57 + 0.36 * seed.x;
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
		power = (0.14 + 0.86 * mass * mass) * (0.10 + 0.59 * pow(flash, 4.0));
		size = 0.49 + 0.59 * mass;
		pigment = mix(pigment, signal_color, step(0.89, seed.z));
	} else if (group < 0.84) {
		float t = orbit_clock * 0.083;
		float a = TAU * seed.x + t * (0.41 + 0.53 * seed.z);
		float z = 2.83 * sin(16.0 * seed.y + t * 0.77);
		float r = 0.97 + 1.40 * seed.z;
		q = vec3(cos(a) * r, sin(a) * r * 0.77, z);
		previous = q;
		glow = smoothstep(0.19, 2.1, z);
		power = (0.11 + 0.31 * mass) * (0.52 + 0.48 * sin(12.0 * seed.y + t * 8.8));
		size = 0.66 + 0.76 * seed.y + 2.10 * glow * mass;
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
	float gate = smoothstep(0.53, 0.94, reveal) * (1.0 - smoothstep(0.0, 0.79, closing));
	gate *= 1.0 - smoothstep(2.11, 3.08, r);
	gate *= 1.0 - smoothstep(1.16, 1.94, abs(p.y));
	gate *= globe_visibility(q, p, radius_px * (pilot ? 0.28 : 1.0));
	if (group > 0.30 && group < 0.84) {
		gate *= 0.15 + 0.85 * smoothstep(0.82, 1.14, r);
	}
	if (flyby && (pilot || group < 0.65)) {
		gate *= smoothstep(0.93, 3.25, elapsed);
	}
	float focal = clamp(eye / max(eye - q.z, 0.1), 0.58, 2.25);
	float detail = smoothstep(30.0, 116.0, whole_radius);
	float aperture = clamp(whole_radius / 205.0, 0.42, 2.2);
	float width = size * aperture * focal;
	gate *= 0.38 + 0.62 * detail;
	float focus = clamp(abs(q.z - 0.15) * 0.27 + glow * 0.51, 0.0, 1.0);
	vec2 motion = (p - project_point(previous)) * radius_px;
	float reach = length(motion);
	vec2 axis = reach > 0.001 ? motion / reach : vec2(1.0, 0.0);
	vec2 tail = vec2(-axis.y, axis.x);
	float extend = min(8.0 * aperture, reach);
	vec2 corner = (UV - 0.5) * width * 6.4;
	VERTEX = p * radius_px + axis * (corner.x + (UV.x - 1.0) * extend) + tail * corner.y;
	if (gate * power < 0.008) {
		VERTEX = vec2(0.0);
	}
	float sun = smoothstep(0.0, 1.67, dot(key_light, q));
	tint = mix(pigment, vec3(1.0), light_theme ? 0.0 : 0.35 * mass * sun);
	brightness = gate * power * COLOR.a * (0.88 + 0.42 * sun) * (light_theme ? 0.47 : 1.0);
	if (pilot) {
		VERTEX = p * radius_px + (UV - 0.5) * 124.0 * clamp(whole_radius / 200.0, 0.34, 2.12) * star;
		brightness = gate * power * COLOR.a * (light_theme ? 0.43 : 1.0);
		tint = pigment;
	}
	defocus = focus;
}

void fragment() {
	vec3 light;
	if (star > 0.0) {
		vec2 lens = (UV - 0.5) * 124.0;
		float d = length(lens);
		float spike = bell(lens.x / 27.0) * bell(lens.y / 0.91) + bell(lens.x / 0.86) * bell(lens.y / 12.0);
		vec3 white = mix(tint, vec3(1.0), 0.82);
		light = white * (1.62 * bell(d / 3.55) + 0.63 * spike);
		light += tint * (0.64 * bell(d / 7.5) + 0.20 * bell(d / 17.0));
	} else {
		float d = length(UV - 0.5);
		float core = bell(d * (9.7 - 5.5 * defocus));
		float halo = bell(d * 4.7);
		float ring = bell((d - 0.29) * 29.0) * smoothstep(0.62, 1.0, defocus);
		light = tint * (core + 0.22 * halo + 0.21 * ring) * (1.24 - 0.71 * defocus);
	}
	COLOR = expose(light) * brightness;
}
