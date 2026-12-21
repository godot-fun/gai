// Plasma peeled off the shell and the surrounding rain of small grains.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_capture.gdshaderinc"

varying vec3 emission;
varying vec3 phase_data;
varying vec3 mist;

// Advance grains and filaments along the same fan. The thin atmosphere of
// a small satellite only stretches a short way ahead of the solid nucleus.
vec2 stream_path(float age, float shear, float peel, float t, vec4 orbit, vec4 seed) {
	float reach = mix(0.24, 1.0, smoothstep(0.14, 0.42, orbit.z));
	float head = min(1.145, age + (0.12 + sqrt(peel) * (0.36 + 0.36 * seed.z)) * reach);
	float phase = mix(age - 0.13 * shear, head, t);
	float flow = 17.0 * phase - 21.0 * age + 4.2 * seed.y;
	float fold = sin(flow + seed.z * 1.8) + 0.35 * sin(2.8 * flow);
	float span = (1.0 - t) * (0.42 + 0.54 * sin(PI * t));
	float wind = orbit.z * ((seed.y - 0.5) * 1.87 + fold * 0.39) * span;
	return vec2(phase, wind);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec4 orbit = u_fall[int(seed.x + 0.5)];
	float age = orbit.x;
	float shear = smoothstep(0.12, 0.82, age);
	float spread = seed.y - 0.5;
	float width;
	float phase;
	float energy;
	float t = UV.x;
	float crosswind;
	float visibility = life(age);
	if (seed.w < 0.16) {
		float lead = 0.20 * shear + 0.08 * seed.z;
		float lag = 0.051 + 0.18 * shear + 0.09 * seed.z;
		phase = age + mix(-lag, lead, t);
		float flow = 14.0 * t + 12.0 * seed.y - 8.0 * age;
		float curl = sin(flow) * (0.08 + 0.21 * seed.z);
		crosswind = (spread * 1.88 + curl) * orbit.z * (1.16 - 0.37 * shear);
		width = orbit.z * (0.012 + 0.26 * seed.z * seed.z);
		float heat = smoothstep(0.16, 0.81, age);
		float density = (0.037 + 0.35 * heat) * (1.0 - 0.75 * seed.z);
		energy = density * (0.44 + 0.56 * sin(17.0 * t - age * 16.0 + 11.0 * seed.z));
		energy += 0.051 * shear;
		energy *= sin(PI * t);
	} else if (seed.w < 0.5) {
		// Roche overflow. The leading atmosphere is captured much earlier
		// than the solid plates. A fan of streams joins the two trajectories.
		float peel = smoothstep(0.07, 0.52, age + 0.08 * seed.z);
		vec2 lane = stream_path(age, shear, peel, t, orbit, seed);
		phase = lane.x;
		crosswind = lane.y;
		float flow = 17.0 * phase - 21.0 * age + 4.2 * seed.y;
		width = orbit.z * (0.02 + 0.31 * seed.z * seed.z) * (1.0 - t * 0.36);
		float knot = pow(0.5 + 0.5 * sin(2.0 * flow + 6.3 * seed.z), 3.0);
		float mass = smoothstep(0.088, 0.46, orbit.z);
		float tail = 1.0 - smoothstep(0.88, 1.14, age);
		energy = (0.14 + 0.85 * mass) * tail * (0.09 + 0.92 * peel) * (0.18 + 0.32 * knot);
		energy *= smoothstep(0.01, 0.28, t) * (1.0 - smoothstep(0.68, 1.0, t));
	} else if (seed.w < 0.84) {
		// The flash follows the last, condensed packet of debris. Integrate
		// its wake along earlier orbit positions, even on the slowest tier.
		float pulse = smoothstep(0.80, 0.988, age) * (1.0 - smoothstep(1.09, 1.29, age));
		float packet = floor(3.0 * seed.z);
		float head = age + 0.075 - 0.071 * packet + 0.009 * spread;
		float trail = 0.027 + 0.045 * seed.z;
		phase = head - (1.0 - t) * trail;
		float stream = 0.5 + 0.5 * cos(23.0 * t + 9.0 * seed.y - age * 33.0);
		crosswind = 0.67 * spread + 0.21 * sin(7.0 * t + seed.y * 3.0 + 9.2 * age);
		width = 0.013 + 0.074 * seed.z * seed.z;
		float tip = exp(-abs(t - 0.91) * 31.0);
		float mass = smoothstep(0.10, 0.45, orbit.z);
		energy = pulse * (0.11 + 1.59 * mass) * (1.7 * tip + 0.24 * t * t + 0.14 * stream);
		energy *= smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.91, 1.0, t));
	} else {
		float angle = 2.0 * PI * seed.y;
		float deviation = sqrt(-log(max(0.0001, seed.z)));
		vec2 swarm = bearing(angle) * deviation;
		float mass = fract(seed.y * 157.19 + seed.z * 43.57);
		phase = age + swarm.x * (0.061 + 0.16 * shear);
		crosswind = swarm.y * orbit.z * (0.94 - 0.28 * shear);
		width = 0.004 + 0.008 * mass * mass;
		energy = (0.037 + 1.34 * pow(mass, 4.0)) * (0.36 + 0.81 * shear);
		if (seed.y < 0.45) {
			float flight = fract(23.0 * seed.y + age * (2.24 + 2.7 * seed.z));
			float peel = smoothstep(0.07, 0.52, age + 0.08 * seed.z);
			vec2 lane = stream_path(age, shear, peel, flight, orbit, vec4(seed.x, seed.y / 0.45, seed.z, seed.w));
			phase = lane.x;
			crosswind = lane.y + 0.39 * orbit.z * swarm.y;
			energy = (0.16 + 1.52 * mass * mass) * sin(flight * PI) * (0.3 + peel);
			energy *= 1.0 - smoothstep(0.89, 1.09, age);
		}
	}
	vec2 center = fall_point(orbit, phase);
	vec2 delta = fall_point(orbit, phase + 0.001) - center;
	vec2 tangent = normalize(delta + vec2(0.000001));
	vec2 side = vec2(-tangent.y, tangent.x);
	float radius = length(center);
	float focus = smoothstep(0.8, 2.7, radius);
	vec2 p = center + side * crosswind * (0.13 + 0.87 * focus);
	float pixel_width = max(1.05, u_shadow * width * (0.5 + 0.5 * focus));
	vec2 shift = side * (2.0 * UV.y - 1.0) * pixel_width;
	if (seed.w > 0.75) {
		float speed = min(length(delta) * 2.0, 0.10);
		shift += tangent * (2.0 * t - 1.0) * (pixel_width * 1.4 + u_shadow * speed);
	}
	VERTEX = u_center + p * u_shadow + shift;
	vec3 tint = fire_color(orbit.w, 0.49 * seed.z + 0.27 * (1.0 - focus));
	if (seed.w > 0.16 && seed.w < 0.5) {
		tint = mix(tint, vec3(1.0, 0.64, 0.26), seed.y * seed.y * 0.53);
	}
	if (seed.w > 0.50 && seed.w < 0.84) {
		float redshift = 1.0 - smoothstep(0.70, 1.07, radius);
		tint = mix(mix(tint, vec3(1.0, 0.86, 0.65), 0.42), vec3(1.0, 0.038, 0.002), redshift);
		energy *= 2.7;
	}
	float scale = min(1.0, width * u_shadow / pixel_width);
	emission = tint * max(0.0, energy) * scale * visibility * u_gain * (0.32 + 0.68 * focus);
	phase_data = vec3(phase, orbit.w, seed.w);
	mist = vec3(1.65 * phase - age * 3.27, seed.y + seed.z * 0.18, seed.z);
}

void fragment() {
	float r = length(FRAGCOORD.xy - u_center) / u_shadow;
	float behind = step(phase_data.y, 0.0) * (1.0 - smoothstep(0.47, 0.8, phase_data.x));
	vec4 bh = texture(bh_tex, FRAGCOORD.xy / u_size);
	float visibility = at_horizon(r) * (1.0 - behind * bh.a) * lane_visibility(bh.rgb, r);
	float y = 2.0 * UV.y - 1.0;
	float light = exp(-y * y * 4.5);
	if (phase_data.z < 0.75) {
		vec2 stream = mist.xy + vec2(0.0, y * 0.14 * mist.z);
		vec2 turbulence = textureLod(noise_tex, stream, 2.4).rg;
		vec2 grain = textureLod(noise_tex, stream * vec2(3.0, 6.0) + turbulence * 0.26, 2.0).gb;
		light *= (0.12 + 4.0 * turbulence.x * turbulence.x) * (0.06 + 1.75 * grain.x);
	} else {
		light *= sin(UV.x * PI);
	}
	// The dense gas also absorbs the dazzling far side of the disk.
	if (phase_data.z < 0.5 || phase_data.z > 0.84) {
		light *= mix(0.23, 1.0, smoothstep(0.78, 1.08, r));
	}
	float density = max(emission.r, emission.b);
	float extinction = smoothstep(1.02, 1.36, r) * density * 0.78;
	COLOR = vec4(emission * light * visibility, min(1.0, extinction * light * visibility));
}
