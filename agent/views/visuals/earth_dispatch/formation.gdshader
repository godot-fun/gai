shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "particle.gdshaderinc"
#include "formation.gdshaderinc"
#include "orbit_plane.gdshaderinc"

uniform int particle_count;
uniform sampler2D coast : filter_linear_mipmap, repeat_enable;
uniform mat3 orientation;
uniform float reveal;
uniform float finale;
uniform float departure;
uniform vec2 afterglow;
uniform int mark;
uniform float whole_radius;
uniform vec2 shutter;
uniform vec3 outcome_color : source_color;

varying vec3 pigment;
varying float alpha;
varying float softness;
varying float thread;

// The slope of the moving front determines when a grain can touch down.
// Follow a tangent just above the surface, then merge at the actual site.
vec3 landfall(vec3 site, vec3 seed, float distance, float t) {
	float lead = distance - dawn_angle(t);
	float free = smoothstep(-0.05, 1.03, lead);
	vec3 tangent = cross(site, key_light);
	tangent *= inversesqrt(dot(tangent, tangent) + 0.0001);
	float twist = (0.12 + 0.31 * seed.y) * free * sign(seed.z - 0.42);
	float height = (0.064 + 0.49 * seed.x * seed.x) * free;
	vec3 point = normalize(site + tangent * twist);
	return point * (1.006 + height);
}

// Two winds leave the sun on opposite tangents, cross in the foreground
// below the night side, then unwind. The pilot and both of its filaments
// follow the same path as the grains shed along their length.
vec3 prominence(float side, float t, float tail, float strand, vec3 scatter) {
	float sweep_angle = 3.91 * smoothstep(-0.03, 0.76, t);
	float arc = sweep_angle - min(1.97, sweep_angle) * tail;
	float trace = smoothstep(0.0, 0.77, tail);
	float roll = arc * 6.8 - t * 16.1 + 1.91 * side;
	float knot = 0.27 * sin(arc * 2.0 - t * 4.71 + 0.82 * side);
	float width = (0.017 + 0.098 * trace) * smoothstep(0.0, 0.22, t);
	float z = 1.0 / eye + knot + width * (strand * sin(roll) + scatter.z);
	vec2 axis = normalize(key_light.xy);
	vec2 dir = axis * cos(arc) + vec2(axis.y, -axis.x) * (side * sin(arc));
	float height = 0.007 + width * (0.91 + 0.53 * strand * cos(roll) + scatter.x);
	float rim = sqrt(max(0.04, 1.0 - z * z));
	return vec3(dir * (rim + height), z);
}

vec3 ribbon_color(float side, float t, float trail) {
	float mix_time = smoothstep(0.13, 0.49, t - 0.072 * side - 0.14 * trail);
	vec3 blue = mix(cold, beam, 0.64);
	return mix(signal_color, blue, mix_time);
}

vec2 assemble(float i, float group, vec3 seed, out vec2 motion, out float size, out vec3 color, out float power, out float blur) {
	vec3 point;
	vec3 previous;
	vec3 blue = mix(cold, beam, 0.46 + 0.51 * seed.z);
	if (group < 0.5) {
		// Equal-area Fibonacci sites. Use the same projection and geographic
		// orientation as the coastline, including at extreme camera angles.
		float y = 1.0 - 4.0 * group;
		float r = sqrt(max(0.0, 1.0 - y * y));
		float u = fract(i * 0.618033989);
		float a = (u - 0.5) * TAU;
		vec3 site = orientation * vec3(r * sin(a), y, r * cos(a));
		float distance = dawn_distance(site);
		float lead = distance - dawn_angle(reveal);
		vec3 geo = textureLod(coast, vec2(u, 0.5 - asin(y) / PI), 0.0).rgb;
		point = landfall(site, seed, distance, reveal);
		previous = landfall(site, seed, distance, reveal - shutter.x);
		float bright = bell(lead * 7.0);
		float lock = smoothstep(-0.23, -0.019, lead) * (1.0 - smoothstep(0.04, 1.22, lead));
		power = lock * (0.23 + 0.58 * geo.r + 0.67 * geo.b) * (0.34 + 0.66 * seed.z);
		color = mix(blue, signal_color, smoothstep(0.32, 0.94, geo.b));
		color = mix(color, vec3(1.0), 0.66 * bright);
		size = 0.61 + 0.45 * seed.x + 0.51 * bright;
	} else {
		float side = mod(i, 2.0) == 0.0 ? 1.0 : -1.0;
		float tail = seed.z;
		float strand = seed.x < 0.5 ? -1.0 : 1.0;
		float spread = 0.22 + 2.81 * pow(seed.y, 4.3);
		float angle = seed.x * TAU * 19.0;
		vec3 scatter = vec3(cos(angle), 0.0, sin(angle)) * spread;
		point = prominence(side, reveal, tail, strand, scatter);
		previous = prominence(side, reveal - shutter.x, tail, strand, scatter);
		float plume = 1.0 - smoothstep(0.05, 1.0, tail);
		float flash = bell((tail - 0.09) * 9.2);
		power = (0.26 * plume + 0.73 * flash) * (0.44 + 0.72 * seed.y);
		power *= smoothstep(0.0, 0.22, reveal) * (1.0 - smoothstep(0.51 + 0.24 * seed.x, 0.94, reveal));
		color = ribbon_color(side, reveal, tail);
		color = mix(color, vec3(1.0), 0.74 * flash);
		size = 0.56 + 0.66 * seed.y + flash * 0.24;
	}
	vec2 p = project_point(point);
	power *= globe_visibility(point, p, radius_px * 0.34);
	power *= smoothstep(0.012, 0.19, reveal) * (1.0 - smoothstep(0.0, 0.11, finale));
	motion = (p - project_point(previous)) * radius_px;
	blur = smoothstep(0.26, 1.16, point.z);
	return p * radius_px;
}

// Both pilots sweep up a trailing skirt of grains as the orbits turn
// face-on. The outer lanes lose angular speed and fall in a little later.
vec3 infall(bool second, vec3 seed, float t, float clock) {
	float tail = seed.x;
	float delay = (0.16 * seed.z + 0.093 * tail) * tail;
	float follow = smoothstep(0.07 + delay, 0.64 + delay, t);
	vec4 plane = flight_track(second, clock, follow);
	float lock = smoothstep(0.370, 0.76 + delay, t);
	float roll = 19.81 * tail + 6.9 * seed.z + 3.2 * t;
	float width = (0.11 + 0.68 * tail) * (0.21 + seed.y * seed.y);
	float fan = sin(PI * follow) + 0.24 * (1.0 - lock);
	float spin = plane.w - tail * (2.93 + 0.94 * seed.z);
	float radius = plane.z + width * fan * (0.63 + 0.84 * cos(roll));
	radius += lock * (0.17 + 0.13 * seed.y + 0.042 * sin(roll)) * tail;
	float pitch = plane.y + width * 0.36 * fan * sin(roll);
	vec3 q = orbit_position(spin, plane.x, clamp(pitch, 0.08, 1.0), radius);
	return q + fan * tail * (0.024 + 0.064 * seed.y) * eddy(q, t * 4.4);
}

// A fraction of the material clears the lens and coasts outwards on
// inclined tangents. The staggered starts keep a single sharp wavefront.
vec3 scatter_point(float group, vec3 seed, float t, float clock) {
	float launch = 0.48 + 0.16 * seed.z;
	float age = smoothstep(launch, 1.1, t);
	float phase = seed.x * TAU + 0.45 * clock;
	float pitch = mix(1.0, 0.56 + seed.y * 0.39, age);
	float tilt = group < 0.22 ? -0.46 : 0.46;
	float drift = (0.55 + 1.77 * seed.y) * age;
	float size = 0.483 + drift;
	float angle = phase + (0.21 + 0.73 * seed.z) * age;
	if (mark < 0) {
		// The two tracks separate along the axes of the two pen strokes.
		float split = smoothstep(0.02, 0.39, age);
		tilt = sign(tilt) * 0.7854;
		pitch = mix(1.0, 0.106 + 0.24 * seed.z, split);
		size += 0.24 * age;
	} else if (mark == 0) {
		// Arrest the orbit, then let the outer grains drop back into the rim.
		float brake = smoothstep(0.0, 0.31, age);
		float back = smoothstep(0.33, 0.92, age);
		pitch = 1.0;
		float band = 0.31 + 0.41 * seed.y + 0.11 * sign(tilt);
		size = 0.483 + band * brake * (1.0 - back);
		angle = phase + sign(tilt) * (0.51 + 0.27 * seed.z) * brake;
	}
	vec3 q = orbit_position(angle, tilt, pitch, size);
	return q + 0.054 * age * eddy(q, t * 1.6);
}

vec2 resolve(float i, float group, vec3 seed, float time, out vec2 motion, out float size, out vec3 color, out float power, out float blur) {
	vec3 point;
	vec3 previous;
	float previous_time = time - shutter.y;
	float previous_clock = orbit_clock - SHUTTER;
	if (group < 0.43) {
		point = scatter_point(group, seed, time, orbit_clock);
		previous = scatter_point(group, seed, previous_time, previous_clock);
		float age = time - 0.48 - 0.16 * seed.z;
		float head = bell((age - 0.23) * 12.0);
		power = smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(0.18, 0.51 + 0.16 * seed.y, age));
		power *= (0.25 + 0.68 * seed.z) * (0.51 + 0.56 * head);
		if (mark <= 0) {
			power *= smoothstep(0.4, 0.55, length(project_point(point)));
		}
		color = mix(outcome_color, vec3(1.0), 0.55 * head * seed.y);
		color = mix(color, signal_color, 0.48 * step(0.89, seed.z));
		size = 0.39 + 0.38 * seed.z + seed.z * seed.y * 0.68;
		blur = smoothstep(0.09, 1.18, point.z);
	} else {
		bool second = mod(i, 2.0) > 0.5;
		point = infall(second, seed, time, orbit_clock);
		previous = infall(second, seed, previous_time, previous_clock);
		float heat = bell((time - 0.53) * 6.9);
		float tail = 1.0 - smoothstep(0.27, 1.0, seed.x);
		power = (0.29 + 0.51 * tail + 0.085 * heat) * (0.36 + 0.77 * seed.y);
		power *= smoothstep(0.05, 0.34, time) * (1.0 - smoothstep(0.56 + 0.19 * seed.y, 0.992, time));
		power *= globe_visibility(point, project_point(point), radius_px);
		power *= 1.0 - 0.39 * smoothstep(0.39, 0.62, time);
		color = mix(second ? beam : signal_color, outcome_color, smoothstep(0.22, 0.69, time));
		color = mix(color, vec3(1.0), 0.32 * heat + 0.29 * tail);
		size = 0.43 + 0.60 * seed.y + 0.12 * heat;
		blur = 0.26 * (1.0 - tail) + 0.21 * abs(point.z);
		motion = (project_point(point) - project_point(previous)) * radius_px;
		return project_point(point) * radius_px;
	}
	vec2 p = project_point(point);
	motion = (p - project_point(previous)) * whole_radius;
	return p * whole_radius;
}

// Four contiguous strips and two diffraction kernels use the final quads
// of the same particle batch. Adjacent segments share an exact endpoint.
vec2 ribbon(int index, vec2 uv, float scale, out vec3 hue, out float power, out float kind) {
	bool lamp = index < 2;
	int path = max(0, index - 2);
	float tail = lamp ? 0.0 : (float(path % 128) + uv.x) / 128.0;
	float side = (lamp ? index == 1 : path >= 256) ? 1.0 : -1.0;
	float strand = (path / 128) % 2 == 0 ? 1.0 : -1.0;
	vec3 point = prominence(side, reveal, tail, strand, vec3(0.0));
	vec2 p = project_point(point);
	float envelope = smoothstep(0.02, 0.19, reveal) * (1.0 - smoothstep(0.52, 0.79, reveal));
	power = envelope * globe_visibility(point, p, radius_px * 0.19) * (1.0 - smoothstep(0.0, 0.11, finale));
	hue = ribbon_color(side, reveal, tail);
	if (lamp) {
		kind = 2.0;
		return p * radius_px + (uv - 0.5) * vec2(158.0, 78.0) * scale;
	}
	vec3 next = prominence(side, reveal, tail + 0.0008, strand, vec3(0.0));
	vec2 tangent = project_point(next) - p;
	vec2 normal = vec2(-tangent.y, tangent.x) / max(0.00001, length(tangent));
	float core = strand > 0.0 ? 1.0 : 0.38;
	power *= core * (1.0 - smoothstep(0.0, 1.0, tail)) * (0.5 + 0.5 * bell(tail * 4.4));
	hue = mix(hue, vec3(1.0), light_theme ? 0.0 : 0.6 * bell(tail * 5.2));
	kind = 1.0;
	return p * radius_px + normal * (uv.y - 0.5) * 24.0 * scale;
}

void vertex() {
	float i = float(INSTANCE_ID);
	float group = (i + 0.5) / float(particle_count);
	vec3 seed = vec3(hash21(vec2(i, 4.6)), hash21(vec2(15.52, i)), hash21(vec2(i, 9.41)));
	vec2 motion;
	float size;
	float power;
	float blur;
	vec3 color;
	float scale = clamp(whole_radius / 182.0, 0.48, 2.86);
	int index = particle_count - INSTANCE_ID - 1;
	float kind = 0.0;
	vec2 center;
	bool closing = finale >= 0.11 || (finale >= 0.0 && reveal >= 1.0);
	if (index < 514 && !closing) {
		center = ribbon(index, UV, scale, color, power, kind);
		blur = 0.0;
	} else {
		// Reuse the outward-moving grains until the trailing light fades.
		// The two new ribbons keep their own instances throughout the join.
		bool coast_out = group < 0.43 && afterglow.y > 0.08;
		if (closing || coast_out) {
			float t = coast_out ? afterglow.x : finale + 0.25 * departure;
			center = resolve(i, group, seed, t, motion, size, color, power, blur);
			if (coast_out) {
				power *= (afterglow.y - 0.08) / 0.92;
			}
		} else {
			center = assemble(i, group, seed, motion, size, color, power, blur);
			if (group < 0.43) {
				power *= 1.0 - smoothstep(0.0, 0.08, afterglow.y);
			}
		}
		float width = scale * size;
		float stretch;
		center += swept_quad(UV, motion, width * 6.8, 22.0 * scale, stretch);
		power *= inversesqrt(1.0 + 0.12 * stretch / width);
	}
	float weight = 0.26 + 0.74 * smoothstep(22.0, 106.0, whole_radius);
	alpha = min(1.0, power) * weight * COLOR.a * (light_theme ? 0.64 : 1.0);
	thread = kind;
	softness = blur;
	pigment = color;
	VERTEX = alpha < 0.003 ? vec2(0.0) : center;
}

void fragment() {
	vec2 uv = UV - 0.5;
	vec3 light;
	if (thread > 1.5) {
		vec2 p = uv * vec2(158.0, 78.0);
		float r = length(p);
		float flare = bell(p.x * 0.034) * (bell(p.y * 1.2) + 0.17 * bell(p.y * 0.31));
		vec3 white = mix(pigment, vec3(1.0), light_theme ? 0.0 : 0.87);
		light = white * (bell(r / 2.38) * 1.81 + 0.56 * flare);
		light += pigment * (0.74 * bell(r / 6.81) + 0.21 * bell(r / 16.0));
	} else if (thread > 0.5) {
		light = pigment * (bell(uv.y * 21.0) + 0.32 * bell(uv.y * 7.1) + 0.16 * bell(uv.y * 3.8));
	} else {
		float d = length(uv);
		float core = bell(d * (9.5 - 3.2 * softness));
		light = pigment * (core + 0.26 * bell(d * 4.5));
	}
	COLOR = expose(light) * alpha;
}
