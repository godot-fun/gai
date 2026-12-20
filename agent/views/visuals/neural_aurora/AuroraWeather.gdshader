shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"

uniform float hold_seconds;

const int SPARK = 0;
const int TRAIL = 1;
const int BLOSSOM = 2;
const int CRYSTAL = 3;
const int GLOW = 4;
const int BIRD = 5;
const int DISCHARGE = 6;

struct Mark {
	vec2 center;
	vec2 radius;
	float angle;
	vec3 light;
	int style;
};

varying flat int motif;
varying flat vec3 ink;
varying flat float key;

vec3 spectral(float h) {
	vec3 hue = 0.5 + 0.5 * cos(TAU * (h + vec3(0.0, 0.667, 0.333)));
	return 0.044 + 0.91 * hue * hue;
}

// Five shells at independently seeded times. Lagging points follow the same
// ballistic path as the head. The last embers peel away under gravity.
Mark chrysanthemum(float i, float t) {
	float shell = floor(i / 864.0);
	float spark = floor(mod(i, 864.0) / 6.0);
	float lag = mod(i, 6.0);
	float id = hash21(vec2(voyage.z * 41.83, shell + 3.11));
	float h = hash21(vec2(spark + 0.142, shell + voyage.z));
	float k = hash21(vec2(spark + 47.1, shell + 2.91));
	float width = min(2.16, extent.x);
	float x = (0.318 * cos(shell * 2.47 + 1.12) + 0.16 * (id - 0.5)) * width;
	if (!vista() && abs(x) < 0.239) {
		x += x < 0.0 ? -0.287 : 0.287;
	}
	vec2 center = vec2(x, (-0.089 - 0.203 * id) * scale_y());
	float when = (0.126 + 0.169 * shell + 0.124 * (id - 0.51)) * hold_seconds;
	float time = t - when;
	float speed = 0.183 + 0.147 * id;
	float duration = 1.12 + 1.16 * h;
	float life = clamp(time / duration, 0.0, 1.0);
	float u = max(0.0, time - (0.029 + 0.014 * h + 0.043 * life) * lag);
	float angle = TAU * k + shell;
	vec2 dir = axis(angle) * sqrt(max(0.0, 1.0 - square(2.0 * h - 1.0)));
	float kind = mod(shell + float(variant_id), 5.0);
	if (kind == 1.0) {
		dir = vec2(1.0, 0.61) * axis(angle) * (0.81 + 0.24 * h);
		dir = turn(0.381) * dir;
	} else if (kind == 2.0) {
		dir = axis(angle) * (0.41 + 0.62 * abs(cos(3.0 * angle))) * (0.81 + 0.26 * h);
	} else if (kind == 3.0) {
		float a = sin(angle);
		dir = vec2(a * a * a, (-13.0 * cos(angle) + 5.0 * cos(2.0 * angle) + 2.0 * cos(3.0 * angle) + cos(4.0 * angle)) / 16.0);
		dir *= 0.74 + 0.28 * h;
	}
	float growth = 1.0 - exp(-2.41 * u);
	vec2 pos = center + dir * speed * growth;
	pos.y += 0.079 * u * u - 0.026 * u;
	vec2 tangent = dir * speed * 2.41 * exp(-2.41 * u) + vec2(0.0, 0.158 * u - 0.026);
	float glow = (1.0 - smoothstep(0.43, 1.0, life)) * exp(-lag * 0.221);
	glow *= (0.46 + 0.69 * square(sin(17.8 * u + 76.2 * k)));
	float pixel = max(1.91 / span, 0.00384);
	vec2 scale = vec2(pixel + 0.029 * length(tangent), pixel);
	vec3 pigment = mix(spectral(id + 0.13 * h), daystar.rgb, 0.23 + 0.57 * life);
	pigment = mix(pigment, vec3(1.0, 0.86, 0.54), exp(-time * 4.81) * step(0.0, time));
	if (time < 0.0) {
		float launch = clamp(1.0 + time / 0.69 - lag * 0.046 - 0.15 * h, 0.0, 1.0);
		pos.y = mix(shoreline(), center.y, 1.0 - square(1.0 - launch));
		pos.x += (k - 0.5) * 0.016 + 0.061 * sin(PI * launch);
		scale = vec2(pixel * 5.7, pixel);
		glow = step(spark, 8.0) * 0.68 * launch * exp(-lag * 0.31);
		tangent = vec2(0.061 * cos(PI * launch), -0.68);
		pigment = daystar.rgb;
	}
	return Mark(pos, scale, atan(tangent.y, tangent.x + 0.00001), pigment * glow * 1.76, SPARK);
}

Mark meteor(float i, float t, vec3 rnd) {
	float f = fract(t * (0.147 + 0.154 * rnd.z) + rnd.x);
	float u = clamp(f / (0.39 + 0.196 * rnd.y), 0.0, 1.0);
	float length_scale = 0.021 + 0.211 * pow(rnd.y, 3.7);
	float angle = 0.44 + 0.43 * voyage.z - 0.32 * rnd.y;
	if (mirror_x() < 0.0) { angle = PI - angle; }
	vec2 pos = vec2((rnd.z - 0.5) * 1.26 * extent.x, -0.579 * extent.y);
	pos += axis(angle) * (0.71 + 0.89 * rnd.x) * u;
	float glow = square(sin(PI * u)) * (0.14 + 0.84 * rnd.y);
	vec3 hue = mix(air.rgb, vec3(1.0, 0.69, 0.32), rnd.x);
	return Mark(pos, vec2(length_scale, max(0.0061, 2.0 / span)), angle, hue * glow * 1.74, TRAIL);
}

// Branches share the main stroke's position at their origin. All segments
// within a stroke use the same clock so a flash never crawls across the sky.
vec2 strike(float u, float id, float branch) {
	float seed = voyage.z * 13.91 + id * 27.0;
	float fork = 0.14 + 0.089 * branch;
	float d = branch < 0.5 ? 0.0 : max(0.0, u - fork);
	float h = u - d;
	float x = 0.27 * extent.x * sin(7.63 * id + seed);
	float noise_big = noise(vec2(h * 6.72, seed));
	float noise_small = noise(vec2(h * 38.37, seed));
	x += 0.18 * (noise_big - 0.5) + 0.069 * (noise_small - 0.5) + 0.022 * (noise(vec2(h * 114.9, seed)) - 0.5);
	float side = mod(branch, 2.0) > 0.5 ? -1.0 : 1.0;
	x += d * side * (0.59 + 0.17 * sin(16.0 * u) + 0.16 * cos(54.0 * u));
	return vec2(x, mix(-0.542 * extent.y, shoreline(), u) - 0.16 * d);
}

Mark storm(float i, float t, vec3 rnd) {
	if (i >= 1152.0) {
		float angle = 1.79 + 0.142 * sin(t * 1.66 + voyage.z * 7.1);
		float u = fract(rnd.z + t * (0.81 + rnd.x));
		vec2 pos = vec2((rnd.y - 0.5) * (extent.x + 0.66), -0.583 * extent.y);
		pos += axis(angle) * u * extent.y;
		float alpha = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.56, 0.76, u));
		return Mark(pos, vec2(0.007 + 0.027 * rnd.x, 0.0016), angle, mix(air.rgb, vec3(1.0), 0.48) * alpha * 0.149, SPARK);
	}
	float id = floor(i / 576.0);
	float branch = floor(mod(i, 576.0) / 96.0);
	float n = mod(i, 96.0);
	float a = branch == 0.0 ? 0.0 : 0.14 + 0.089 * branch;
	float b = branch == 0.0 ? 1.0 : a + 0.251;
	float start = (0.21 + id * 0.46 + 0.27 * (voyage.z - 0.5)) * hold_seconds;
	float u = t - start;
	float flash = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.184, 1.151, u));
	flash *= 0.79 + 0.21 * cos(19.0 * u);
	vec2 head = strike(mix(a, b, n / 96.0), id, branch);
	vec2 tail = strike(mix(a, b, (n + 1.0) / 96.0), id, branch);
	vec2 dir = head - tail;
	float width = branch < 0.5 ? 0.026 : 0.014;
	float light = flash * (branch < 0.5 ? 1.32 : 0.57 * (1.0 - n / 96.0));
	vec3 color = mix(air.rgb, vec3(0.86, 0.89, 1.0), 0.63);
	return Mark(0.5 * (head + tail), vec2(0.5 * length(dir) + width * 0.37, width), atan(dir.y, dir.x), color * light, DISCHARGE);
}

Mark migration(float i, float t, vec3 rnd) {
	float flock = floor(i / 11.0);
	float j = mod(i, 11.0) - 5.0;
	float offset = hash21(vec2(flock + 1.36, voyage.z * 11.3));
	float phase = (t / hold_seconds - 0.5) * (1.19 + 0.67 * offset) + 0.31 * sin(4.91 * flock);
	float x = phase * (extent.x + 0.44) - 0.048 * abs(j) + 0.04 * rnd.x;
	float y = -0.324 + 0.327 * offset + 0.023 * j + 0.068 * sin(2.9 * x + 7.1 * offset);
	float wing = 0.005 + 0.014 * offset;
	float angle = 0.294 * cos(3.1 * x + 7.1 * offset);
	vec3 pigment = mix(daystar.rgb, vec3(0.73, 0.94, 1.0), rnd.y) * (0.26 + 0.51 * offset);
	return Mark(vec2(x, y * scale_y()), vec2(wing, wing * 0.93), angle, pigment, BIRD);
}

// Chains of drifting lights occasionally draw together and cross the
// picture in the shape of a thin, wavering ribbon before dispersing.
Mark airborne(float i, float t, vec3 rnd) {
	float d = rnd.z * rnd.z;
	float radius = 0.0034 + 0.012 * d;
	float u = fract(0.034 * t * (0.91 + 2.73 * d) + rnd.x);
	float x = (rnd.y - 0.5) * (extent.x + 0.31);
	x += 0.13 * sin(0.63 * t + 13.1 * u + 7.62 * voyage.z);
	vec2 pos = vec2(x, (u - 0.5) * (extent.y + 0.136));
	float angle = 0.714 * t + 3.6 * rnd.z + 0.61 * sin(t * 1.71 + i);
	if (weather == PETALS) {
		vec2 shape = vec2(0.21 + 0.69 * abs(cos(t * 2.61 + 9.44 * rnd.x)), 1.31);
		vec3 hue = mix(vec3(1.0, 0.049, 0.157), vec3(1.0, 0.69, 0.51), rnd.y);
		return Mark(pos, radius * shape, angle, hue * (0.11 + 0.47 * d), BLOSSOM);
	}
	if (weather == SNOW) {
		vec3 hue = mix(air.rgb, vec3(0.76, 0.964, 1.0), rnd.x);
		return Mark(pos, vec2(radius * 1.34), angle, hue * (0.119 + 0.38 * d), CRYSTAL);
	}
	pos.y = -pos.y;
	float flicker = square(0.5 + 0.5 * sin(2.46 * t + rnd.y * 46.1));
	float gather = square(sin(clamp(voyage.y * 1.42 - 0.16 * voyage.z, 0.0, 1.0) * PI));
	float theta = TAU * rnd.x + 1.29 * t;
	vec2 orbit = vec2(0.557 * cos(theta), 0.214 * sin(2.0 * theta) - 0.061);
	orbit = turn(-0.24 + 0.116 * t) * orbit;
	pos = mix(pos, orbit + pos * 0.089, gather * (0.66 + 0.34 * smoothstep(0.21, 0.48, rnd.y)));
	vec3 hue = mix(vec3(0.53, 1.0, 0.071), daystar.rgb, rnd.z);
	return Mark(pos, vec2(0.0051 + 0.023 * d), angle, hue * (0.064 + 0.79 * flicker), GLOW);
}

Mark jet(float i, float t, vec3 rnd) {
	float group = floor(i / 510.0);
	float loc = 0.364 * (group - 2.0);
	float phase = t * 0.59 + 0.162 * group + 0.51 * voyage.z;
	float life = fract(phase + rnd.x * 0.19 + 0.49 * rnd.z);
	float height = 0.261 + 0.327 * square(sin(phase * 2.14 - group));
	float spread = (rnd.y - 0.5) * (0.19 + 0.43 * rnd.z);
	float power = (0.21 + 0.79 * rnd.y) * (0.151 + 0.86 * sin(PI * life));
	float h = height * (0.61 + 0.39 * rnd.x);
	float x = loc + life * (spread + 0.119 * sin(phase * 3.7));
	float y = shoreline() - h * life * (1.0 - life) * 4.0;
	float a = atan((2.0 * life - 1.0) * 4.0 * h, spread + 0.119 * sin(phase * 3.7));
	vec3 color = mix(jewel.rgb, daystar.rgb, 0.5 + 0.5 * cos(group * 2.21 + 1.3 * t));
	vec2 size = vec2(0.0046 + 0.021 * abs(life - 0.5), max(0.00274, 1.56 / span));
	return Mark(vec2(x, y), size, a, color * power * 0.93, SPARK);
}

void vertex() {
	float i = float(INSTANCE_ID);
	vec2 index = vec2(mod(i, 83.0), floor(i / 83.0)) + voyage.z * 6.7;
	vec3 rnd = vec3(hash21(index), hash21(index + 1.91), hash21(index + 47.01));
	key = rnd.z;
	float t = voyage.y * hold_seconds;
	Mark item;
	if (weather == FIREWORKS) {
		item = chrysanthemum(i, t);
	} else if (weather == METEORS) {
		item = meteor(i, t, rnd);
	} else if (weather == STORM) {
		item = storm(i, t, rnd);
	} else if (weather == FLOCK) {
		item = migration(i, t, rnd);
	} else if (weather == FOUNTAIN) {
		item = jet(i, t, rnd);
	} else {
		item = airborne(i, t, rnd);
	}
	motif = item.style;
	float reveal = smoothstep(-0.12, 0.103, voyage.y) * (1.0 - smoothstep(0.88, 1.12, voyage.y));
	float volume = vista() ? 1.0 : 0.61 * smoothstep(0.124, 0.456, length(item.center));
	if (shared_stage) {
		volume *= 0.24 + 0.64 * smoothstep(0.21, 0.46, length(item.center - framing.xy));
	}
	if (subject == AURORA) { volume *= 0.49; }
	ink = item.light * (reveal * volume * voyage.w);
	vec2 offset = turn(item.angle) * ((UV - 0.5) * 2.0 * item.radius);
	vec2 pos = item.center + offset;
	pos.x *= mirror_x();
	VERTEX = pos * span;
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float strength = exp(-dot(p, p) * 5.73);
	if (motif == DISCHARGE) {
		strength = (0.97 * exp(-abs(p.y) * 12.0) + 0.31 * exp(-r * 3.6)) * (1.0 - smoothstep(0.33, 1.0, abs(p.x)));
	} else if (motif == TRAIL) {
		float x = p.x - 0.86;
		strength = exp(-abs(p.y) * 6.7) * exp(-abs(x) * 1.89);
		strength += exp(-length(vec2(x * 5.7, p.y)) * 4.67);
		strength *= 1.0 - smoothstep(0.871, 1.0, abs(p.x));
	} else if (motif == BLOSSOM) {
		float profile = length(vec2(p.x * (1.16 + 0.39 * p.y), p.y));
		float tip = 0.22 * exp(-12.0 * abs(p.x)) * smoothstep(0.37, 0.61, -p.y);
		strength = (1.0 - smoothstep(0.64, 0.87, profile + tip)) * (0.37 + 0.31 * sin(PI * p.x) + 0.24 * exp(-abs(p.x) * 11.0));
	} else if (motif == CRYSTAL) {
		float theta = atan(p.y, p.x + 0.0001);
		float spoke = abs(sin(theta * 3.0)) * r;
		float arm = abs(spoke - 0.68 * (r - 0.43));
		strength = (exp(-spoke * 16.0) + 0.68 * exp(-arm * 24.0)) * (1.0 - smoothstep(0.61, 0.91, r));
	} else if (motif == GLOW) {
		strength = 1.84 * exp(-r * 12.47) + 0.29 * exp(-r * 4.61);
	} else if (motif == BIRD) {
		float flap = sin(7.41 * voyage.x + 6.1 * key);
		float s = abs(p.x);
		float distance = p.y - (0.69 * flap - 0.47 * cos(2.87 * s)) * s;
		strength = exp(-abs(distance) / (0.053 + 0.066 * (1.0 - s))) * (1.0 - smoothstep(0.53, 0.99, s));
	}
	COLOR = vec4(ink * strength, 0.0);
}
