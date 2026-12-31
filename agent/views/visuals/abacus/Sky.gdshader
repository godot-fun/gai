shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

uniform vec4 shock;
uniform bool daylight;
uniform vec3 tint : source_color;
uniform vec2 field;
uniform float phase;
uniform float winding;
// Content, reasoning, decimal carry, tool activity.
uniform vec4 activity;
uniform float ending;
uniform vec2 chime;

float line(float d, float width, float pixel) {
	return 1.0 - smoothstep(width - pixel * 0.45, width + pixel * 0.75, abs(d));
}

#include "res://agent/views/visuals/abacus/Landscape.gdshaderinc"

mat2 turn(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

// Two counter-rotating scales. Measure in arc length to keep the engraved
// divisions equally thin at all orientations and avoid a seam at ±pi.
float scale_marks(float r, float a, float count, float width, float pixel) {
	float sector = abs(fract(a * count / TAU + 0.5) - 0.5) * TAU * r / count;
	return line(sector, width, pixel);
}

float dial(vec2 p, float pixel, float t) {
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float outer = a + 0.036 * t + winding;
	float inner = a - 0.058 * t - winding;
	float engraving = 0.33 * line(r - 4.87, 0.004, pixel);
	engraving += 0.65 * line(r - 4.58, 0.008, pixel) + 0.42 * line(r - 4.53, 0.004, pixel);
	engraving += 0.46 * line(r - 4.01, 0.006, pixel) + 0.35 * line(r - 3.73, 0.004, pixel);
	if (r > 4.57 && r < 4.88) {
		engraving += 0.55 * scale_marks(r, outer, 300.0, 0.005, pixel) * line(r - 4.635, 0.041, pixel);
		engraving += 0.75 * scale_marks(r, outer, 60.0, 0.008, pixel) * line(r - 4.69, 0.095, pixel);
		engraving += 0.72 * scale_marks(r, outer, 12.0, 0.017, pixel) * line(r - 4.72, 0.126, pixel);
	}
	if (r > 3.68 && r < 4.58) {
		float window = abs(fract(inner * 24.0 / TAU + 0.5) - 0.5);
		engraving += 0.62 * line(r - 4.39, 0.008, pixel) * smoothstep(0.09, 0.14, window);
		engraving += line(abs(r - 4.39) + window * 0.98 - 0.083, 0.007, pixel);
		engraving += 0.46 * scale_marks(r, inner, 144.0, 0.005, pixel) * line(r - 3.94, 0.044, pixel);
		engraving += 0.5 * scale_marks(r, inner, 24.0, 0.012, pixel) * line(r - 3.87, 0.13, pixel);
	}
	// Petal-shaped divisions swept by the inner escapement.
	float lobe = 3.46 + 0.49 * cos(inner * 8.0);
	engraving += 0.23 * line(r - lobe, 0.006, pixel * 1.5);
	engraving += 0.17 * line(r - lobe + 0.07, 0.004, pixel * 1.5);
	engraving += 0.19 * line(r - 3.30, 0.004, pixel);
	float glint = pow(0.5 + 0.5 * cos(5.0 * a + t * 0.67), 8.0);
	// A carry sends a wave around the graduated ring in both directions.
	float wave = abs(abs(a) - 3.7 * (1.0 - activity.z));
	glint += 2.7 * activity.z * exp(-wave * 4.0);
	return engraving * (0.58 + glint * 0.84) * smoothstep(2.9, 4.2, r);
}

// A moon-phase complication sits over the outer scale. Its six smaller
// apertures show adjacent phases along the same graduated arc.
vec2 lunar_crown(vec2 p, float pixel, float t) {
	vec2 q = p + vec2(0.0, 4.87);
	float d = length(q);
	float angle = atan(q.y, q.x + 0.00001);
	float sweep = length(p) - 4.87;
	float fade = 1.0 - smoothstep(1.76, 2.49, abs(q.x));
	float frame = (0.51 * line(sweep - 0.113, 0.006, pixel) + 0.31 * line(sweep - 0.148, 0.004, pixel)) * fade;
	frame += 0.72 * line(d - 0.269, 0.01, pixel) + line(d - 0.234, 0.005, pixel);
	frame += 0.66 * line(d - 0.346, 0.004, pixel);
	frame += line(d - 0.316, 0.036, pixel) * scale_marks(d, angle - t * 0.079, 36.0, 0.005, pixel) * 0.67;
	frame += line(d - 0.381, 0.067, pixel) * scale_marks(d, angle, 8.0, 0.008, pixel);
	float theta = atan(p.x, -p.y + 0.0001);
	float slot = clamp(round(theta / 0.109), -3.0, 3.0);
	float radius = abs(slot) < 0.5 ? 0.176 : 0.047;
	vec2 orb = p - (4.87 + step(0.5, abs(slot)) * 0.114) * vec2(sin(slot * 0.109), -cos(slot * 0.109));
	if (abs(slot) > 0.5) {
		frame += line(length(orb) - 0.075, 0.006, pixel);
	}
	float mask = 1.0 - smoothstep(radius - pixel, radius + pixel, length(orb));
	vec3 n = vec3(orb / radius, sqrt(max(0.0, 1.0 - dot(orb, orb) / (radius * radius))));
	float cycle = t * 0.112 + 0.94 * slot + 1.34;
	float light = smoothstep(-0.12, 0.11, dot(n, vec3(sin(cycle), -0.18, cos(cycle))));
	float glow = exp(-5.2 * d) * (0.83 + 0.31 * activity.w + 0.39 * activity.z);
	float halo = smoothstep(0.184, 0.205, d);
	return vec2(frame * halo * fade + mask * (0.14 + 0.86 * light), glow + 0.64 * mask * light);
}

// A pulse pushes an engraved wave through the dial, then breaks it up
// into spokes of gold leaf. Positions depend on the age of this event.
vec3 corona(vec2 p, float pixel) {
	float age = chime.x;
	float radius = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float power = chime.y * smoothstep(0.0, 0.20, age) * (1.0 - smoothstep(0.36, 1.0, age));
	float front = 3.42 + (1.0 - (1.0 - age) * (1.0 - age)) * 3.81;
	float phase_angle = angle + 0.069 * age;
	float spoke = phase_angle * 512.0 / TAU;
	float ray = mix(hash21(vec2(mod(floor(spoke), 512.0), 31.77)),
			hash21(vec2(mod(floor(spoke) + 1.0, 512.0), 31.77)), smoothstep(0.0, 1.0, fract(spoke)));
	float trail = exp(-abs(radius - front - 0.12 * sin(12.0 * angle)) * 2.62);
	float sun = exp(-abs(radius - 4.77) * 1.55) * smoothstep(2.1, 3.72, radius);
	float fan = (0.043 + 0.59 * pow(ray, 6.0)) * (0.38 * sun + trail);
	float d = radius - front;
	float crest = d + 0.098 * cos(phase_angle * 24.0);
	float hoop = line(d, 0.013, pixel) + line(crest, 0.006, pixel);
	hoop += 0.46 * line(crest + 0.078, 0.005, pixel);
	hoop += line(d + 0.112, 0.067, pixel) * scale_marks(radius, phase_angle, 168.0, 0.008, pixel);
	hoop *= 0.31 + 0.69 * pow(0.5 + 0.5 * cos(phase_angle * 6.0), 2.0);
	float filings = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = 89.0 + 48.0 * float(i);
		float along = k * (angle + age * (0.11 * float(i) - 0.043)) / TAU;
		vec2 id = vec2(floor(along), float(i) + 2.7);
		float seed = hash21(id);
		float dx = (fract(along) - 0.15 - 0.72 * hash21(id + 1.7)) * radius * TAU / k;
		float dy = radius - 3.95 - age * (1.64 + seed * 4.7);
		float point = length(vec2(dx, dy * (0.19 + 0.72 * seed)));
		filings += 0.94 * line(point, 0.006 + 0.021 * seed, pixel) + 0.39 * exp(-point * 19.0);
	}
	return vec3(sun * 0.51 + trail * 0.23, hoop + fan + trail * 0.079, filings) * power;
}

float stars(vec2 p, float pixel, float t, float density) {
	vec2 cell = floor(p);
	vec2 offset = vec2(hash21(cell + 9.0), hash21(cell + 3.0));
	vec2 point = fract(p) - 0.10 - offset * 0.80;
	float seed = hash21(cell);
	float r = length(point);
	float size = 0.006 + 0.028 * pow(seed, 9.0);
	float flicker = 0.6 + 0.4 * sin(seed * 124.0 + t * (0.85 + offset.x * 2.6));
	float star = line(r, size, pixel);
	star += 0.32 * exp(-r * 27.0);
	float ray = exp(-abs(point.x * point.y) * 3700.0 - r * 14.0);
	return (star + 0.93 * ray * smoothstep(0.91, 0.99, seed)) * flicker * smoothstep(1.0 - density, 1.0, seed);
}

// A folded sheet of silk, with narrow warp threads, an illuminated selvage
// and loose gold leaf suspended along the current.
vec3 silk(vec2 p, float t, float pixel, float offset) {
	float u = p.x;
	float scroll = u * 0.54 + t * 0.34 + offset;
	float bend = 0.68 * sin(scroll) + 0.34 * sin(u * 1.08 - t * 0.21 + offset);
	float center = 1.28 * sin(0.48 * u + 0.36 * sin(t * 0.32) + offset) + bend;
	float width = 0.76 + 0.47 * cos(scroll * 1.62 - t * 0.38) + 0.16 * sin(u * 1.4);
	float v = (p.y - center) / width;
	float soft = exp(-1.2 * v * v);
	float ridge = v + 0.22 * sin(u * 0.84 + t * 0.47 + v * 1.3);
	float fiber = 0.5 + 0.5 * cos(ridge * 87.0 + 2.0 * sin(23.0 * v + u));
	fiber = fiber * fiber * (1.0 - smoothstep(0.012, 0.063, pixel / width));
	float ink = stone_noise(vec2(scroll * 1.6, v * 8.0 + 0.3 * t));
	float fold = pow(0.5 + 0.5 * cos(ridge * 8.0 + scroll), 3.0);
	float veil = soft * (0.10 + 0.46 * fold + 0.55 * fiber) * (0.31 + 0.85 * ink);
	float edge = line(ridge * width, 0.007, pixel * 1.55);
	edge += 0.48 * line((ridge - 0.058) * width, 0.003, pixel * 1.55);
	edge += 0.51 * line((v + 0.65) * width, 0.004, pixel * 1.5);
	float shimmer = pow(0.5 + 0.5 * cos(u * 1.8 + t * 1.3), 3.0);
	float gilt = (edge + exp(-15.0 * abs(ridge) * width) * 0.42) * (0.46 + 0.63 * shimmer);
	float dust = stars(vec2(u + t * 0.38, p.y - center) * 6.0, pixel * 6.0, t, 0.52);
	return vec3(veil, gilt, dust * exp(-0.72 * v * v));
}

float orbit(vec2 p, float tilt, vec2 axes, float pixel, float angle) {
	vec2 q = turn(tilt) * p;
	vec2 ellipse = q / axes;
	float d = (length(ellipse) - 1.0) / max(length(ellipse / axes), 0.001);
	float theta = atan(ellipse.y, ellipse.x + 0.0001);
	float halo = pow(0.5 + 0.5 * cos(theta - angle), 19.0);
	float loop = line(d, 0.005 + 0.004 * halo, pixel) * (0.23 + halo);
	float pearl = length(q - axes * vec2(cos(angle), sin(angle)));
	return loop + 0.44 * exp(-abs(d) * 13.0) * halo + 1.55 * line(pearl, 0.055, pixel) + 1.26 * exp(-pearl * 10.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * field;
	p += refract_wave(p, shock);
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float t = phase;
	float expand = smoothstep(0.0, 1.27, t);
	float power = activity.x + 0.75 * activity.z;
	float drift = activity.y * 0.42 + activity.w * 0.46;
	float r = length(p);
	vec3 gold = daylight ? vec3(0.64, 0.359, 0.057) : vec3(1.0, 0.69, 0.31);
	vec3 cool = daylight ? vec3(0.04, 0.36, 0.40) : vec3(0.048, 0.56, 0.56);
	cool = mix(cool, tint, 0.23);
	vec3 pearl = daylight ? vec3(0.61, 0.41, 0.12) : vec3(1.0, 0.92, 0.66);

	// Keep the space between the rods quiet.
	float outside = smoothstep(4.23, 5.82, abs(p.x) + 0.38 * abs(p.y));
	float flank = smoothstep(3.7, 5.36, abs(p.x));
	float edge = 1.0 - smoothstep(0.37, 0.54, abs(UV.x - 0.5));
	vec2 q = p / (0.58 + 0.42 * expand + 0.13 * ending);
	float brass = dial(q, pixel, t);
	vec2 moon = vec2(0.0);
	float crown = 0.0;
	if (q.y < -4.22 && abs(q.x) < 2.5) {
		moon = lunar_crown(q, pixel, t);
		crown = 1.0 - smoothstep(0.256, 0.298, length(q + vec2(0.0, 4.87)));
		brass = brass * (1.0 - crown) + moon.x;
	}
	float orbit_light = orbit(q, 0.32 + 0.06 * sin(t * 0.21), vec2(6.76, 3.23), pixel, t * 0.37);
	orbit_light += orbit(q, -0.26 + 0.065 * sin(t * 0.33), vec2(6.12, 3.0), pixel, -t * 0.56 - 0.43);
	brass += orbit_light * (0.19 + 0.83 * smoothstep(3.58, 5.22, r)) * (1.0 + drift);
	float stars_far = stars(p * 2.15 + t * vec2(0.038, -0.057), pixel * 2.15, t, 0.65);
	stars_far += 0.52 * stars(p * 4.3 - vec2(0.11, 0.074) * t, pixel * 4.3, t, 0.58);
	stars_far *= 0.13 + 0.75 * smoothstep(3.0, 5.0, r);
	vec3 fabric = vec3(0.0);
	if (outside > 0.0) {
		fabric = silk(p, t, pixel, 0.0) + 0.74 * silk(vec2(-p.x, p.y - 0.5), t * 0.86, pixel, 0.78);
		fabric *= outside * edge * (0.72 + 0.35 * power + 0.28 * drift);
	}

	float haze = exp(-0.065 * dot(p, p)) * 0.28;
	haze += exp(-abs(r - 4.27) * 1.3) * 0.13;
	float mist = stone_noise(p * 0.59 + vec2(0.0, t * 0.06));
	haze *= (0.24 + mist) * (0.75 + 0.3 * drift);
	float ink = haze * 0.54 + fabric.x * 0.72;
	float foil = 0.88 * brass + fabric.y * 0.78 + moon.y * 0.24;
	float star = stars_far * (daylight ? 0.42 : 1.0) + fabric.z * 1.66 + moon.y * (daylight ? 0.26 : 0.63);
	foil += 0.10 * exp(-abs(r - 4.61) * 10.0) * (1.0 + power);
	if (chime.x < 1.0 && chime.y > 0.0 && r > 2.14) {
		vec3 crest = corona(p, pixel);
		ink += crest.x;
		foil += crest.y;
		star += crest.z;
	}
	float alpha = max(0.001, ink + foil + star);
	vec3 rgb = (cool * ink + gold * foil + pearl * star) / alpha;
	float fade = (1.0 - smoothstep(0.417, 0.511, abs(UV.y - 0.5)));
	fade = mix(1.0, fade, flank);
	vec3 panorama = landscape(p, pixel, t, drift);
	// Quiet the wash under the calligraphy without cutting a hard circle.
	vec3 face = daylight ? vec3(1.0, 0.971, 0.878) : vec3(0.011, 0.059, 0.098);
	float enamel = (1.0 - smoothstep(0.18, 0.56, abs(length(q) - 4.23))) * expand;
	panorama = mix(panorama, face, max(crown, 0.68 * enamel));
	vec3 art = mix(panorama, rgb, min(1.0, alpha * (daylight ? 0.86 : 1.0)) * fade);
	COLOR = vec4(art, COLOR.a * (1.0 - 0.93 * ending));
}
