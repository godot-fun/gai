// Matter between the eye and the disk. Individual particles fill a
// cylinder around the line of sight. Motion and size both come from
// their projected depth, including the length of the shutter exposure.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 u_center;
uniform vec2 u_size;
uniform float u_focus;
uniform float u_distance;
uniform float u_shadow;
uniform float u_bank;
uniform float u_gain;
// Advance in columns, rate in columns per second, rush and bank offset.
uniform vec4 u_flight;

varying vec4 grain;
varying vec4 surface;
varying vec3 stroke;
varying vec2 source;

vec3 position_at(float age, vec3 orbit, float track, vec3 scatter) {
	float depth = 21.0 * (1.02 - age);
	float angle = orbit.x + orbit.z * (age + 0.37 * age * age) + u_bank;
	// Rocks approach the axis before the observer catches them.
	float lead = 1.0 - smoothstep(0.455, 0.587, age);
	float impact = orbit.y;
	if (track == 0.0) {
		impact += 2.2 * lead;
		angle -= 0.235 * lead;
	} else if (track == 1.0) {
		angle -= 0.68 * (1.0 - smoothstep(0.19, 0.47, age));
	}
	vec2 radial = vec2(cos(angle), sin(angle));
	vec2 xy = radial * impact;
	xy += mat2(radial, vec2(-radial.y, radial.x)) * scatter.xy * (0.56 + 0.65 * age);
	depth += scatter.z * smoothstep(1.0, 3.0, depth);
	xy += u_flight.w * vec2(-0.42, 0.15) * age;
	return vec3(xy, depth);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float drift = 0.75 + 0.125 * floor(7.0 * seed.z);
	bool close_pass = seed.x < (seed.w < 0.5 ? 36.0 : 195.0);
	float track = close_pass ? mod(seed.x, 3.0) : -1.0;
	bool chip = close_pass && (seed.x > 2.5 || seed.w > 0.5);
	float lead = track < 0.5 ? 0.41 : (track < 1.5 ? 0.14 : 0.889);
	if (close_pass) {
		drift = 1.0;
	}
	float cycle = (close_pass ? lead : seed.y) + drift * u_flight.x;
	// Speeds are multiples of 1/8. The pattern meets itself across the
	// 256-column clock wrap, even when a fragment straddles the cut.
	float epoch = mod(floor(cycle), 32.0);
	vec3 key = eh_hash33(vec3(seed.yz * 301.0, epoch));
	float age = fract(cycle);
	float bend = -0.18 + (key.x - 0.5) * 0.32;
	vec3 orbit = vec3(TAU * key.y, 0.84 + 4.02 * seed.z, bend);
	// A few large fragments graze the edges of the frustum. A new
	// encounter brings them in from another direction.
	float rock_radius = 0.57 - 0.074 * track;
	vec3 scatter = vec3(0.0);
	if (close_pass) {
		orbit.z = -0.19;
		orbit.xy = track < 0.5 ? vec2(3.32, 2.87) : (track < 1.5 ? vec2(0.1, 2.2) : vec2(2.8, 1.69));
		// Leave more room for each flyby along the long axis of a phone.
		orbit.x -= 1.22 * (1.0 - smoothstep(0.77, 1.4, u_size.x / u_size.y));
		orbit.x += 1.7 * (epoch - step(1.5, track));
		if (chip) {
			float tail = 0.85 + 2.54 * seed.z * seed.z;
			float launch = TAU * seed.y + 2.8 * age;
			scatter = rock_radius * vec3(-tail + 0.64 * cos(launch), 1.37 * sin(launch), 2.0 * key.y - 0.72);
			scatter.y *= 0.34 + 0.84 * key.z;
		}
		key.x = track == 1.0 ? 0.91 : 0.27;
	}
	vec3 p = position_at(age, orbit, track, scatter);
	float scale = u_focus / p.z;
	vec2 center = p.xy * scale;
	float exposure = u_flight.y * drift * (0.023 + 0.108 * u_flight.z);
	vec3 earlier = position_at(age - exposure, orbit, track, scatter);
	vec2 delta = center - earlier.xy * u_focus / earlier.z;
	float speed = length(delta);
	vec2 tangent = delta / max(1e-5, speed);
	float radius = length(center) / u_shadow;
	float fade = smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(0.86, 1.0, age));
	fade *= 1.0 - smoothstep(0.71, 0.99, p.z / u_distance);
	fade *= (0.44 + 0.56 * smoothstep(0.95, 1.53, radius));
	float mass = key.z;
	float spin = TAU * seed.y + age * (2.4 + 6.5 * key.x);
	vec2 uv = 2.0 * UV - 1.0;
	vec2 offset;
	float size = 0.0;
	float half_trail = 0.0;
	if (seed.w > 0.5) {
		float physical = scale * (0.0011 + 0.0051 * pow(mass, 7.0));
		size = max(physical, 0.74);
		half_trail = 0.5 * speed;
		vec2 extended = uv * vec2(half_trail + 3.0 * size, 3.0 * size);
		offset = mat2(tangent, vec2(-tangent.y, tangent.x)) * (extended - vec2(half_trail, 0.0));
		uv = extended / size;
		fade *= physical / size;
	} else {
		size = scale * (0.019 + 0.28 * pow(mass, 5.7));
		if (close_pass) {
			size = scale * rock_radius * (chip ? 0.031 + 0.16 * mass * mass : 1.0);
		}
		uv *= 1.39;
		offset = uv * size;
	}
	source = -normalize(p.xy + vec2(0.0001));
	surface = vec4(key.x, mass, seed.y, spin);
	grain = vec4(uv, seed.w, fade * u_gain);
	stroke = vec3(half_trail / size, size, speed);
	// Collapse quads before the fragment stage once a pass has faded out.
	VERTEX = grain.w > 0.0005 ? u_center + center + offset : vec2(-1.0);
}

vec4 spark(vec2 uv, float span, float heat, float power) {
	float dist = max(0.0, abs(uv.x) - span);
	float r2 = dist * dist + uv.y * uv.y;
	float along = smoothstep(-span - 0.71, span + 0.71, uv.x);
	float core = exp(-r2 * 2.4);
	float glow = exp(-r2 * 0.52);
	float beam = (core * 0.92 + glow * 0.18) * (0.026 + along * along * along);
	vec3 tint = mix(vec3(1.0, 0.36, 0.089), vec3(0.16, 0.57, 1.0), smoothstep(0.42, 0.63, heat));
	tint += vec3(0.46, 0.45, 0.46) * core * along;
	float flux = (0.013 + pow(power, 4.2) * 0.83) * (0.61 + 1.16 * u_flight.z);
	return vec4(tint * beam * flux, 0.0);
}

// Fragments turn around individual axes. Sample the noise in body
// coordinates, so ridges on the limb rotate with the illuminated face.
vec3 mineral(vec3 p, float frequency, float lod) {
	vec2 a = vec2(p.x - 0.53 * p.z, p.y + 0.41 * p.z);
	vec2 b = vec2(p.z + 0.58 * p.x, p.x - 0.31 * p.y);
	return 0.59 * textureLod(noise_tex, a * frequency + surface.z, lod).rgb
		+ 0.41 * textureLod(noise_tex, b * frequency + surface.x, lod).gbr;
}

float rock_sdf(vec3 p, float lod) {
	vec3 strata = mineral(p, 0.25, lod);
	float r = length(p * vec3(0.92, 1.26, 1.04)) - 0.775;
	float cut = max(abs(dot(p, vec3(0.80, 0.48, 0.37))) - 0.63, dot(p, vec3(-0.67, 0.24, 0.7)) - 0.55);
	return max(r, cut) + dot(strata - vec3(0.46, 0.38, 0.45), vec3(0.415, 0.238, 0.11));
}

vec4 basalt(vec2 uv, float spin, float salt, float heat) {
	if (dot(uv, uv) > 1.34) {
		return vec4(0.0);
	}
	vec3 axis = normalize(vec3(cos(salt * 17.0), sin(salt * 17.0), heat - 0.52));
	vec3 pivot = normalize(cross(axis, vec3(0.0, 0.0, 1.0)));
	vec3 side = pivot * cos(spin) + cross(axis, pivot) * sin(spin);
	mat3 basis = mat3(axis, side, cross(axis, side));
	vec3 ray = vec3(0.0, 0.0, -1.0) * basis;
	vec3 p = vec3(uv, 1.01) * basis;
	float lod = clamp(log2(max(1.0, 123.0 / stroke.y)), 0.0, 6.0);
	float pixel = clamp(0.78 / stroke.y, 0.005, 0.22);
	float blur = max(pixel, min(0.15, stroke.z * 0.044 / stroke.y));
	float near_hit = 1.3;
	float t = 0.0;
	for (int i = 0; i < 22; i++) {
		float d = rock_sdf(p, lod);
		near_hit = min(near_hit, d);
		if (d < pixel * 0.41 || t > 2.0) {
			break;
		}
		float step_size = max(d * 0.53, 0.006);
		t += step_size;
		p += step_size * ray;
	}
	float opacity = 1.0 - smoothstep(pixel * 0.42, blur * 1.42, near_hit);
	if (opacity < 0.001) {
		return vec4(0.0);
	}
	// Tetrahedral gradient of the eroded crust.
	vec2 h = vec2(1.0, -1.0);
	float offset = 0.022 + pixel * 0.45;
	vec3 n = h.xyy * rock_sdf(p + h.xyy * offset, lod) + h.yyx * rock_sdf(p + h.yyx * offset, lod);
	n += h.yxy * rock_sdf(p + h.yxy * offset, lod) + h.xxx * rock_sdf(p + h.xxx * offset, lod);
	vec3 strata = mineral(p, 0.37, lod);
	vec3 grit = mineral(p + (strata - 0.45) * 0.057, 1.12, lod + 0.4);
	n = normalize(basis * normalize(n) + 0.89 * (grit - vec3(0.49, 0.39, 0.45)));
	float edge = clamp(length(uv) * 1.15, 0.0, 1.0);
	float facing = dot(uv, source);
	float glint = smoothstep(0.06, 0.64, facing);
	float light = max(dot(n, normalize(vec3(source, -0.57))), 0.0);
	float rim = pow(1.0 - max(n.z, 0.0), 2.5);
	vec3 lava = mix(vec3(1.0, 0.25, 0.034), vec3(0.14, 0.52, 1.0), smoothstep(0.59, 0.87, heat));
	float valleys = smoothstep(0.32, 0.77, 0.84 * strata.r + 0.55 * grit.g);
	vec3 cold = mix(vec3(0.001, 0.002, 0.005), vec3(0.018, 0.046, 0.105), valleys * (0.38 + edge));
	float fire = smoothstep(0.51, 0.76, strata.g + 0.26 * grit.g);
	float crack = exp(-abs(strata.r + 0.31 * grit.r - 0.53) * 116.0) * fire;
	float seam = crack * (0.042 + 1.31 * glint) + (0.004 + 0.095 * glint) * fire * fire;
	float ground = (0.21 + 1.32 * grit.g) * (0.11 + strata.g);
	float lit = ground * (light * light + rim * glint * 1.8) * smoothstep(-0.05, 0.57, facing);
	float vein = exp(-abs(0.52 - strata.r - 0.17 * grit.g) * 67.0);
	seam += 0.19 * vein * (0.11 + fire) * (0.36 + 1.81 * glint);
	vec3 col = cold * (0.16 + 0.71 * grit.r) + lava * (1.66 * lit + seam * (0.25 + u_flight.z));
	col += vec3(0.8, 0.66, 0.4) * max(0.0, lit - 0.7);
	return vec4(col * opacity, opacity);
}

void fragment() {
	float r = length(FRAGCOORD.xy - u_center) / u_shadow;
	float gate = smoothstep(0.91, 1.24, r) * grain.w;
	vec4 col;
	if (gate < 0.0005) {
		col = vec4(0.0);
	} else if (grain.z > 0.5) {
		col = spark(grain.xy, stroke.x, surface.x, surface.y);
	} else {
		col = basalt(grain.xy, surface.w, surface.z, surface.x);
	}
	COLOR = col * gate;
}
