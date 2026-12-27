shader_type canvas_item;
render_mode unshaded;

// Coordinates are in units of the short side, with y positive down.
// This layer is removed completely once the first landscape has opened.
uniform vec2 view;
uniform float t;
uniform float night;
uniform vec4 jade;           // center, radius and rotation
uniform vec2 plunge;
uniform vec4 lights;         // solar and lunar centers
uniform float caption_y;
uniform vec4 strokes;        // cut, half spacing, half span, separation
uniform float horizon;
uniform vec4 shaping;        // bend, wetting, return to center, engraved rim
uniform vec2 descent;
uniform vec2 impact;         // elapsed since the jade and compass closures

#include "TaiChiNoise.gdshaderinc"

uniform float drop_time;
const float EPSILON = 0.00001;

vec3 dawn() {
	return mix(vec3(0.75, 0.129, 0.032), vec3(1.0, 0.564, 0.156), night);
}
vec3 ivory() {
	return mix(vec3(0.45, 0.161, 0.062), vec3(1.0, 0.944, 0.733), night);
}
vec3 sea() {
	return mix(vec3(0.012, 0.24, 0.37), vec3(0.09, 0.687, 0.939), night);
}
vec3 frost() {
	return mix(vec3(0.014, 0.11, 0.21), vec3(0.685, 0.988, 1.0), night);
}
vec3 void_ink() {
	return mix(vec3(1.0, 0.988, 0.93), vec3(0.012, 0.022, 0.058), night);
}
float sq(float x) {
	return x * x;
}
float peak(float x, float width) {
	return exp(-abs(x) / width);
}
float bell(float x, float width) {
	return exp(-sq(x / width));
}
float interval(float x, float a, float b, float c, float d) {
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x));
}
mat2 spin(float rad) {
	vec2 axis = vec2(cos(rad), sin(rad));
	return mat2(axis, vec2(-axis.y, axis.x));
}

// Random marks carried by the field in which they were born. A nonuniform
// cell frame stretches points into comets without stepping a simulation.
float spindrift(vec2 q, vec2 size, float seed) {
	vec3 star = star_cell(floor(q) + seed);
	vec2 d = (fract(q) - 0.5 - (star.xy - 0.5) * 0.73) / size;
	return exp(-dot(d, d)) * smoothstep(0.29, 1.0, star.z);
}

// A star cuts an opening through two banks of cloud. The vertical
// gradients move with the drawing tips and curl back near the edges.
vec4 first_light(vec4 base, vec2 p, float px) {
	float h = strokes.x;
	float split = strokes.w;
	float line_y = h * (1.0 - split);
	float x = abs(p.x);
	float y = p.y - line_y;
	float side = smoothstep(-0.079, 0.079, y) * 2.0 - 1.0;
	float gold = 1.0 - smoothstep(-0.009 - split * 0.043, 0.009 + split * 0.043, y);
	vec3 tint = mix(sea(), dawn(), gold);
	vec3 shine = mix(frost(), ivory(), gold);
	float since = t - drop_time;
	float flash = peak(since - 0.051, 0.14);
	float open = 1.0 - exp(-max(0.0, since) * 2.15);
	float travel = 1.36 * open;
	float breath = smoothstep(0.03, 0.42, t);
	float radius = length(vec2(x,y));
	float sky = interval(t, 0.0, 0.52, 4.27, 6.12);
	float guard = 1.0 - 0.77 * (1.0 - smoothstep(0.045, 0.167, abs(p.y + 0.034))) * (1.0 - smoothstep(0.34, 0.56, x)) * (1.0 - split);
	float reach = 1.0 - smoothstep(travel - 0.064, travel + 0.03, x);
	float seam = abs(y) - split * strokes.y;
	float scale = abs(seam);
	float wake = peak(x - travel, 0.10);
	float surge = interval(t, drop_time, 0.974, 2.18, 3.2);
	float break_ink = smoothstep(3.87, 5.82, t);
	float age = max(since - x * 0.49, 0.0);
	// Two layers of fluid, folded at different frequencies to break the
	// symmetry. While they draw apart, keep an unlit band between the lines.
	float advection = (1.0 - exp(-age * 0.48)) * p.x / (x + 0.41);
	vec2 v = vec2(p.x - 0.26 * advection, y - side * (0.109 * age + 0.05 * x));
	float whirl = 0.075 * sin(5.8 * v.x + t) + 0.033 * sin(10.0 * v.x - 1.5 * t);
	float f = fbm(v * vec2(3.3, 6.5) + vec2(0.0, whirl * 2.0), 0.71);
	float d = fbm(v * vec2(7.1, 12.5) + 2.3 * f + whirl * 5.3, 1.81);
	float ribbon = seam + whirl * (0.48 + 0.65 * x) + (f - 0.45) * (0.085 + 0.22 * x) + (d - 0.48) * 0.077;
	float bank = 0.038 + x * 0.188 + 0.084 * open + 0.07 * split;
	float volume = peak(ribbon - bank * (0.75 + 0.46 * sin(x * 6.0 - t)), bank * 0.42);
	float veil = peak(ribbon - bank * 1.12, bank * 0.84);
	float weight = sky * (0.25 + 0.75 * reach) * guard * (0.38 + 0.73 * smoothstep(-0.009, 0.031, seam));
	float tuft = cloud_noise(v * vec2(32.0, 149.0) + 5.0 * d + f * 3.1);
	float granule = cloud_noise(v * vec2(75.0, 310.0) + 7.0 * tuft + f * 4.1);
	float grain = 0.21 + 0.64 * d + 0.38 * tuft + 0.26 * granule;
	float mist = volume * grain * smoothstep(0.14, 0.81, f + 0.27 * tuft);
	float filaments = smoothstep(0.58, 0.97, sin(ribbon * 133.0 - 6.0 * d + t * 1.8)) * 0.38 + 0.62;
	float air_glow = weight * (veil * grain * 0.27 + mist * filaments * 1.19);
	vec3 deep = mix(tint, mix(vec3(0.89, 0.807, 0.675), vec3(0.072, 0.05, 0.124), night), 0.73);
	base = wash(base, deep, weight * veil * 0.73);
	base = wash(base, tint, air_glow * (0.55 + 0.24 * night));
	base = wash(base, shine, weight * pow(max(0.0, mist), 2.2) * filaments * 0.88);
	// Specks and the narrow gold and blue edges inherit the same displacement.
	float silk = peak(ribbon - bank * 0.36, 0.006) + 0.64 * peak(ribbon - bank * 0.48, 0.003);
	float glitter = spindrift((spin(0.46) * v + 0.018 * vec2(f,d)) * vec2(81.0, 78.0), vec2(0.088, 0.078), 4.0);
	base = wash(base, shine, weight * (0.32 * silk + 1.68 * glitter * veil * grain));
	// A long-lived, sharp edge sits on each physical stroke, even on
	// a narrow screen. The second stroke is interrupted in the middle.
	float span = strokes.z;
	float slit = pow(split, 1.5) * span * 0.13;
	float gap = smoothstep(slit - 0.014, slit + 0.012, x);
	float edge = mix(1.0, gap, split * (1.0 - gold)) * (1.0 - smoothstep(span * 0.89, span * 1.07, x));
	float fire = (1.0 - break_ink) * reach * (0.97 * surge + 0.75 * split) * edge;
	float line = peak(seam, 0.024 + 0.043 * flash) * (0.72 + 0.51 * d);
	float threads = 0.5 + 0.5 * cos(930.0 * seam + 2.2 * f + x * 12.0 - t * 2.4);
	base = wash(base, tint, fire * line * (0.48 + 0.35 * threads));
	base = wash(base, shine, fire * (peak(seam, 0.003 + px) + 0.45 * line * line));
	// Large spark on impact and the reflected wave racing down the lake.
	float pop = peak(y, 0.009 + flash * 0.034) * surge * reach * (1.0 - smoothstep(2.18, 2.76, t));
	float round_wave = length(vec2(p.x, y * 3.6));
	float ripple = peak(round_wave - since * 0.99, 0.013) + 0.41 * peak(round_wave - since * 0.72, 0.006);
	ripple *= 1.0 - smoothstep(0.55, 1.53, since);
	// The falling point first punches through, then the energy travels
	// outward in two long, ragged sheets on the same moving crest.
	if (since > 0.0 && since < 1.87) {
		float punch = interval(since, 0.0, 0.067, 0.147, 0.68);
		float front = travel - x;
		float recoil = interval(since, 0.0, 0.079, 0.29, 1.32);
		vec2 axis = vec2(p.x, 2.53 * y);
		float sight = length(axis);
		axis /= sight + EPSILON;
		float ray = cloud_noise(axis * 35.6 + d * 0.25);
		float whisk = cloud_noise(axis * 133.0 + x * 0.74);
		float shock = bell(sight - 2.62 * since, 0.086 + 0.055 * ray);
		float blade = peak(sight, 0.14 + sq(ray) * 0.54 + 0.14 * whisk);
		float crack = (0.23 + 0.74 * sq(whisk) + 0.91 * sq(ray)) * (blade + 0.29 * shock);
		crack *= 1.0 - smoothstep(5.73 * since, 5.73 * since + 0.43, sight);
		float cut = p.y - h + side * (0.079 * (tuft - 0.5) + 0.15 * (f - 0.46));
		float spray = peak(front, 0.197) * peak(cut, 0.029 + 0.104 * sq(granule));
		float whorl = peak(abs(cut) - abs(front) * 0.51, 0.034) * peak(front, 0.34);
		float particle = spindrift(vec2(front * 17.0, cut * 63.0), vec2(0.24, 0.095), 9.0);
		float burst = (0.74 * spray + 0.46 * whorl) * (0.43 + 0.98 * granule + 0.34 * tuft);
		float flash_guard = guard * (0.62 + 0.38 * night);
		float current = interval(since, 0.05, 0.31, 0.95, 1.87);
		float glow = peak(y, 0.063 + 0.176 * sq(cloud_noise(vec2(54.0 * p.x + 2.13 * y, t))));
		glow *= peak(y, 0.17) * reach * current * (0.19 + 0.59 * sq(granule));
		base = wash(base, tint, flash_guard * (1.06 * crack * punch + burst * recoil + glow));
		base = wash(base, shine, flash_guard * ((0.79 * crack + 0.61 * shock) * punch + (0.58 * sq(burst) + 2.32 * particle * spray) * recoil));
	}
	float core = bell(radius, 0.17) * flash + 0.67 * peak(radius, 0.36) * flash;
	base = wash(base, ivory(), pop + 0.82 * ripple * surge + core + 0.85 * wake * peak(y, 0.088) * surge);
	if (t < 1.22) {
		vec2 fall = p - plunge;
		float halo = max(0.25, breath) * (1.0 - smoothstep(drop_time, 1.22, t));
		float shaft = peak(fall.x, 0.003 + 0.004 * flash) * peak(fall.y, 0.19);
		float spark = peak(length(fall), 0.042 + 0.05 * flash);
		base = wash(base, dawn(), halo * (spark * 1.7 + shaft * 0.56 + 0.34 * peak(fall.x, 0.066) * peak(fall.y, 0.29)));
		base = wash(base, ivory(), halo * (2.5 * spark * spark + shaft * 0.91));
	}
	return base;
}

// A gold arc unfurls above the unbroken stroke. Its blue counterpart
// unwinds beneath the divided stroke. Both are tethered to the moving
// bodies, including during the brief crossing of the two paths.
vec4 silk_wake(vec4 base, vec2 p, vec2 anchor, float signum, float px) {
	float born = interval(t, 2.65, 3.94, 4.64, 5.88);
	float wind = smoothstep(2.66, 4.42, t);
	float curl = smoothstep(4.26, 5.88, t);
	vec2 u = spin(0.38 * curl + 0.23 * sq(curl)) * (p - anchor) * signum;
	float x = abs(u.x);
	float k = smoothstep(-0.24, 0.18, u.x);
	float pitch = 0.48 - 0.34 * k - 0.25 * curl;
	float loft = -0.09 * sin(x * 4.3 + k * 0.55) - pitch * x + 0.031;
	float approach = 1.0 - smoothstep(0.0, 0.23, x - wind * (0.64 + k * 0.61));
	float near_line = (p.y - strokes.x * (1.0 - strokes.w)) * signum + strokes.y * strokes.w;
	float rest = 1.0 - smoothstep(-0.064, 0.032, near_line);
	float energy = born * approach * mix(rest, 0.65, curl);
	if (energy < 0.0001) {
		return base;
	}
	vec2 v = vec2(6.33 * x - 1.87 * t, (u.y - loft) * 13.82);
	float body = fbm(v * 0.37, signum);
	float drift = cloud_noise(v * 1.11 + body * 3.81);
	float hair = cloud_noise(v * vec2(6.4, 13.01) + 3.34 * drift + 2.37 * body);
	float phase = v.x * 2.04 + 3.53 * body + 0.91 * drift;
	float bend = (body - 0.48) * 0.10 + 0.022 * (drift - 0.5);
	float strand = u.y - loft + bend;
	float spread = (0.02 + 0.065 * smoothstep(0.0, 0.64, x)) * (0.81 + 0.23 * body);
	float wing = strand - spread * cos(phase);
	float halo = peak(wing, 0.037 + 0.15 * x);
	float feather = peak(abs(strand) - spread, 0.028 + 0.068 * x);
	float folded = 0.5 + 0.5 * sin(272.7 * strand - 6.25 * drift + 3.16 * hair);
	float lace = peak(wing, px + 0.0016) + 0.57 * peak(wing + 0.015, px);
	lace += 0.81 * peak(strand + spread * sin(phase + 0.42), 0.0026);
	float clouds = (0.53 * feather + 0.74 * halo) * (0.26 + 0.64 * hair + 0.49 * drift);
	float spray = spindrift(vec2(39.93 * x - t * 14.78, strand * 72.0), vec2(0.145, 0.086), 18.2);
	vec3 pigment = signum > 0.0 ? dawn() : sea();
	vec3 light = signum > 0.0 ? ivory() : frost();
	float weight = energy * (0.61 + 0.39 * night);
	base = wash(base, pigment, weight * clouds * (0.53 + 0.45 * folded));
	return wash(base, light, weight * (0.75 * lace + 0.36 * sq(clouds) * folded + 2.3 * spray * halo));
}


// Twin rivers of fine metal and suspended pigment feed the two eyes.
// The noisy angle is reconstructed as a vector to keep its seam invisible.
vec4 confluence(vec4 base, vec2 p, float px) {
	vec2 q = p - jade.xy;
	float r = length(q);
	vec2 axis = q / (r + EPSILON);
	float since = impact.x;
	float show = interval(t, 4.05, 5.81, 8.0, 12.09);
	float gather = smoothstep(5.07, 6.93, t);
	float release = smoothstep(-0.08, 0.62, since);
	float breathing = interval(t, 6.48, 7.03, 7.22, 8.81);
	float ring_r = jade.z;
	float shell = r - ring_r;
	float inside = 1.0 - smoothstep(-0.07, 0.045, shell);
	float disk = 1.0 - smoothstep(-0.002, 0.002, shell);
	float cutoff = 1.0 - 0.77 * shaping.y * inside;
	float fade = (1.0 - smoothstep(0.032, 0.11, abs(q.y - 0.36))) * (1.0 - smoothstep(0.18, 0.39, abs(q.x)));
	float weight = show * (1.0 - 0.86 * fade * smoothstep(6.34, 7.04, t));
	// Cloud bands orbit the opening. They tighten before the fast release
	// and draw into the shrinking instrument over the following two seconds.
	float drive = t * 0.63 + gather * 1.98 + release * 0.54 + abs(jade.w) * 0.44;
	float twist = 6.7 * r - drive + 0.73 * log(0.08 + r);
	vec2 field = spin(twist) * q;
	float fog = fbm(field * vec2(3.82, 6.33) - t * 0.17, 2.26);
	float whorl = cloud_noise(field * vec2(14.7, 28.1) - fog * 1.8 + t * 0.13);
	float fleck = cloud_noise(field * vec2(48.0, 164.0) + 1.94 * whorl + fog * 3.42);
	float d = field.y + (fog - 0.49) * 0.19 + (whorl - 0.5) * 0.038;
	float silk = 0.5 + 0.5 * cos(d * 322.0 + fleck * 2.76 + 3.87 * fog + whorl * 6.08);
	float breadth = 0.07 + 0.23 * r;
	float cloud = peak(d, breadth) * (0.13 + fog * 0.76 + whorl * 0.54 + fleck * 0.36);
	cloud *= 0.76 + 0.24 * silk;
	float dust = peak(d + 0.028, 0.023) * (0.11 + fleck * 0.71) + peak(d - 0.075, 0.007) * 0.49;
	float stars = spindrift(95.0 * field, vec2(0.097, 0.087), 0.0);
	float vein = 0.48 * peak(d + 0.018, 0.002) + 0.35 * peak(d + 0.055, 0.005) + 0.38 * peak(d - 0.05, 0.003);
	float temperature = smoothstep(-0.22, 0.22, field.x);
	vec3 tint = mix(sea(), dawn(), temperature);
	vec3 shine = mix(frost(), ivory(), temperature);
	vec3 hue = mix(tint, mix(vec3(0.97, 0.92, 0.83), vec3(0.058, 0.015, 0.149), night), 0.62);
	float turning = weight * (1.0 - 0.64 * release + 0.28 * smoothstep(7.83, 10.3, t));
	base = wash(base, void_ink(), show * (0.14 + 0.75 * inside));
	base = wash(base, hue, turning * (0.18 + 0.71 * cloud));
	base = wash(base, tint, turning * (0.53 * cloud * cloud + 0.29 * dust));
	base = wash(base, shine, turning * (vein + 0.18 * dust + stars * (0.37 + 1.9 * cloud)));
	// A pair of luminous streams orbit the pearls inside the forming shell.
	if (r < 0.33 && shaping.y < 1.0) {
		vec2 delta = vec2(0.0, 0.1425);
		float pair = smoothstep(-0.09, 0.09, q.y - 0.082 * sin(7.6 * q.x));
		vec2 arm = q - delta * (pair * 2.0 - 1.0);
		float radius = length(arm);
		float spiral = dot(spin(radius * 26.0 - 3.1 * t) * arm, vec2(1.0, 0.0));
		float stream = peak(spiral + (whorl - 0.5) * 0.037, 0.017 + 0.31 * radius);
		float power = disk * gather * (1.0 - shaping.y) * (0.4 + 0.55 * fleck + 0.43 * silk);
		base = wash(base, mix(sea(), dawn(), pair), stream * power * 0.85);
		base = wash(base, mix(frost(), ivory(), pair), power * (0.36 * stream * stream + stars));
	}
	// Serrated rays are stationary in angle, so they expand without shimmer.
	float ray = cloud_noise(axis * 56.0 + 0.4 * t);
	float flame = cloud_noise(axis * 13.6 + 0.81 * t + 3.0 * shell + 0.24 * ray);
	float wire = cloud_noise(axis * 186.0 + 0.49 * t);
	float flux = max(0.0, ray * ray + 0.66 * wire + 0.75 * flame);
	float prominence = peak(shell, 0.016 + flame * flame * 0.069 + ray * 0.018);
	float blade = peak(shell, (0.068 + ray * 0.17) * (0.46 + breathing));
	float rays = blade * (0.063 + 0.31 * sq(wire * ray) + 0.34 * sq(ray) * flame);
	float edge = peak(shell, px * 1.35 + 0.0011);
	float outshine = cutoff * weight * smoothstep(0.49, 1.0, shaping.x);
	float furnace = 0.44 + 0.56 * breathing;
	base = wash(base, mix(tint, dawn(), 0.68), outshine * furnace * (prominence * 1.28 + 1.94 * rays));
	base = wash(base, mix(shine, ivory(), 0.77), outshine * (edge + prominence * 0.39 * flux * furnace));
	// A single displaced front, echoed in the water, travels beyond the frame.
	float wave_radius = ring_r + 1.52 * since;
	float jolt = interval(since, -0.055, 0.043, 0.12, 0.68);
	float delta = r - wave_radius - 0.014 * (ray - 0.44) * smoothstep(0.0, 0.25, since);
	float front = peak(delta, 0.013) + 0.41 * peak(delta + 0.049, 0.008);
	float shafts = (0.072 + sq(flux) * 0.19) * bell(delta, 0.351);
	base = wash(base, dawn(), jolt * (front + 0.37 * peak(delta, 0.14) + shafts * 1.19));
	base = wash(base, ivory(), jolt * (front * 1.04 + 0.78 * shafts + peak(shell, 0.07)));
	return base;
}

// Sunlight and a crescent of reflected light over the shadowed moon.
// They have identical falling orbits half a revolution apart.
vec4 eclipse(vec4 base, vec2 p, float px) {
	vec2 a = p - lights.xy;
	vec2 b = p - lights.zw;
	bool solar = dot(a, a) < dot(b, b);
	vec2 v = solar ? a : b;
	float r = length(v);
	float appear = interval(t, 2.53, 3.44, 6.64, 7.10);
	float size = mix(0.008, 0.078, smoothstep(2.62, 3.82, t));
	size *= 1.0 - 0.616 * smoothstep(4.7, 6.74, t);
	if (t > 9.0) {
		float slide = solar ? descent.x : descent.y;
		appear = smoothstep(10.07, 11.21, t) * (1.0 - smoothstep(0.72, 1.0, slide));
		size = 0.083 * (0.18 + 0.82 * smoothstep(10.10, 11.39, t)) * (1.0 - 0.74 * slide);
	}
	// Soften only the light spilling between the two bodies. Truncating a
	// broad glow at the bisector would leave a moving color discontinuity.
	float separation = abs(length(a) - length(b));
	float near_light = peak(r - size, size * 1.32) * smoothstep(0.0, 0.155, separation);
	vec3 tint = solar ? dawn() : sea();
	vec3 shine = solar ? ivory() : frost();
	base = wash(base, tint, near_light * 0.51 * appear);
	if (r < size * 3.5 && appear > 0.001) {
		vec2 q = v / size;
		float rad = r / size;
		float plume = appear * (1.0 - smoothstep(2.27, 3.45, rad)) * smoothstep(0.0, 0.094, separation);
		float angle = atan(v.y, v.x + EPSILON);
		vec2 axis = v / (r + EPSILON);
		float flares = cloud_noise(axis * 22.0 - t * 0.81 + rad * 2.16);
		float rough = cloud_noise(axis * 86.0 + rad * 0.47);
		float spike = peak(rad - 1.0, 0.081 + flares * flares * 0.42 + rough * 0.035);
		float etched = peak(r - size * 1.23, px * 0.86) + 0.68 * peak(r - size * 1.39, px * 0.92);
		etched *= 0.43 + 0.57 * smoothstep(-0.46, 0.3, cos(angle * 2.0 + t * 2.65));
		float rays = (0.53 + 0.47 * cos(angle * 48.0)) * bell(rad - 1.31, 0.061);
		base = wash(base, shine, plume * (spike * (0.66 + rough * 0.7) + etched * 0.75 + rays * 0.75));
		float globe = 1.0 - smoothstep(size - px, size + px, r);
		float marble = fbm(q * 4.31 + vec2(t * 0.39, 1.47), 3.1);
		float scab = cloud_noise(q * 16.7 - 2.3 * marble);
		float bright = 1.0 - smoothstep(0.88, 0.92, length(q - vec2(-0.49, -0.104)));
		float phase = solar ? 0.89 - 0.19 * rad - 0.48 * marble + scab * 0.45 : 0.86 * (1.0 - bright);
		vec3 pigment = mix(tint, shine, clamp(phase + 0.3 * max(0.0, rad - 0.68), 0.0, 1.0));
		vec3 face = solar ? pigment : mix(void_ink(), pigment, 0.057 + phase + 0.24 * (scab - 0.5) + 0.12 * marble);
		base = wash(base, face, appear * globe);
		base = wash(base, shine, appear * peak(r - size, 1.55 * px));
	}
	return base;
}

#include "TaiChiCanopy.gdshaderinc"
#include "TaiChiCrowning.gdshaderinc"


void fragment() {
	float side = min(view.x, view.y);
	vec2 p = (UV - 0.5) * view / side;
	float px = 1.0 / side;
	vec4 base = vec4(0.0);
	if (t < 6.12) {
		base = first_light(base, p, px);
	}
	if (t > 2.65 && t < 5.88) {
		base = silk_wake(base, p, lights.xy, 1.0, px);
		base = silk_wake(base, p, lights.zw, -1.0, px);
	}
	if (t > 4.05 && t < 12.09) {
		base = confluence(base, p, px);
	}
	if (t > 8.53 && t < 24.88) {
		base = canopy(base, p, px);
	}
	if ((t > 2.53 && t < 7.10) || (t > 10.05 && t < 14.44)) {
		base = eclipse(base, p, px);
	}
	if (t > 12.43 && t < 15.28) {
		base = meridians(base, p, px);
	}
	if (t > 14.21 && t < 23.71) {
		base = waterways(base, p, px);
	}
	if (t > 13.7 && t < 20.5) {
		base = four_skies(base, p, px);
	}
	if (t > 17.42 && t < 24.32) {
		base = eight_gates(base, p, px);
	}
	if (t > 21.41) {
		base = firmament(base, p - jade.xy, px);
	}
	if (impact.y > -1.90 && impact.y < 4.24) {
		base = coronation(base, p - jade.xy, px);
	}
	// Ink and starlight continue behind the lettering without swallowing it.
	if (t < 10.68) {
		float x = abs(p.x);
		float row = 1.0 - smoothstep(0.025, 0.092, abs(p.y - caption_y));
		float bar = (1.0 - smoothstep(0.242, 0.34, x)) * row;
		float along = smoothstep(strokes.z * 0.91, strokes.z * 1.04, x);
		float ends = peak(abs(p.y) - strokes.y, 0.081) * along;
		float shelter = interval(t, 2.79, 3.66, 4.67, 5.52) * max(bar, ends);
		float title_y = jade.y + 0.285 + min(82.0, view.y * 0.11) / side;
		float title = 1.0 - smoothstep(0.038, 0.114, abs(p.y - title_y - 0.016));
		float width = mix(0.434, 0.22, smoothstep(0.5, 0.95, view.x / view.y) * smoothstep(180.0, 387.0, side));
		title *= 1.0 - smoothstep(width, width + 0.12, x);
		shelter = max(shelter, interval(t, 6.44, 7.02, 8.84, 10.68) * title);
		base = wash(base, void_ink(), 0.73 * shelter);
	}
	COLOR *= vec4(base.rgb / max(0.0001, base.a), base.a);
}
