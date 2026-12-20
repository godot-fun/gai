// Two full, animated views meet here. All distances are measured in units
// of the shorter edge. The second viewport is never sampled during a dust cut.
uniform int portal;
uniform vec4 route; // time in [0, 1], outgoing and incoming seeds, path ID

const int IRIS = 1;
const int TIDAL = 2;
const int PRISMS = 3;
const int PAPER = 4;
const int VEINS = 5;
const int LANTERNS = 6;
const int ECLIPSE_GATE = 7;
const int LOUVRES = 8;

struct Seam {
	float distance;
	float soft;
	vec3 glow;
	vec2 bend;
};

float seam_line(float d, float px) {
	return exp(-abs(d) / max(0.00121, px)) + 0.23 * exp(-abs(d) * 206.0) + 0.073 * exp(-abs(d) * 41.1);
}

vec3 seam_spectrum(float a, float s) {
	vec3 dawn = mix(vec3(1.0, 0.376, 0.073), vec3(1.0, 0.087, 0.484), route.y);
	vec3 dusk = mix(vec3(0.041, 0.67, 1.0), vec3(0.123, 1.0, 0.726), route.z);
	return mix(dawn, dusk, 0.5 + 0.5 * sin(a + 3.0 * s));
}

// Counter-rotating brass rings and engraved tick marks on a spherical bevel.
Seam iris_seam(vec2 p, float u, float px) {
	vec2 c = (route.yz - 0.5) * min(extent, vec2(1.93)) * (0.491 - 0.44 * u);
	vec2 q = p - c;
	float r = length(q);
	float a = atan(q.y, q.x + 0.000001);
	float n = 6.0 + mod(route.w, 7.0);
	float radius = mix(-0.146, 0.326, smoothstep(0.0, 0.537, u));
	radius += (0.561 * length(extent) - 0.097) * smoothstep(0.548, 1.0, u);
	float d = r - radius;
	float s = sin(n * (a + u * 1.93));
	float edge = d - 0.036 * s * s;
	float ornament = 0.72 * seam_line(d + 0.012, px) + 0.91 * seam_line(edge, px);
	ornament += 0.38 * seam_line(d - 0.044, px) + 0.31 * seam_line(d - 0.029 - 0.027 * sin(n * a - u * 12.16), px);
	float tick = abs(sin(9.0 * n * (a - u * 0.73))) * r / n;
	ornament += 0.63 * seam_line(tick, px) * (1.0 - smoothstep(0.007, 0.010, abs(d - 0.052)));
	float knots = length(vec2(d - 0.041, s * r / n));
	vec3 jewel_light = seam_spectrum(a * n * 0.5 - 7.14 * u, u) * (2.18 * exp(-knots * 89.1) + 0.61 * seam_line(knots - 0.012, px));
	vec3 brass = mix(vec3(1.0, 0.488, 0.103), vec3(1.0, 0.876, 0.619), 0.55 + 0.45 * cos(a * 9.0 - 12.1 * u));
	vec2 bevel = q * (0.033 * exp(-abs(d) * 32.4) / max(r, 0.011));
	return Seam(d, 0.0021, brass * ornament + jewel_light, bevel);
}

// A curling edge bends the view on the wet side. A second row of ripples
// disperses into individually advected flecks as the crest passes.
Seam tidal_seam(vec2 p, float u, float px) {
	float ripples = turbulence(vec2(6.36 * p.x - 3.09 * u, p.y * 4.93 + 1.13 * u) + 7.18 * route.z);
	float t = 6.23 * u;
	float crest = 0.131 * sin(4.14 * p.x + t + route.z * TAU);
	crest += 0.071 * sin(7.94 * p.x - t * 1.14) + 0.117 * (ripples - 0.5);
	float d = (-p.y - (u - 0.5) * (extent.y + 0.775)) + crest;
	float foam = turbulence(vec2(p.x * 26.5 - 1.74 * u, d * 31.4) + 3.64 * ripples);
	float line = d + (foam - 0.5) * 0.063;
	float mist = exp(-abs(d) * 10.61);
	float lace = seam_line(line, px) * 0.89 + 0.48 * seam_line(d - 0.046 + 0.091 * foam, px);
	lace += seam_line(d + 0.123 - 0.047 * cos(67.1 * ripples), px) * 0.16;
	float spray = noise(p * vec2(451.2, 306.81) - 171.0 * u + foam * 17.6);
	lace += 1.81 * smoothstep(0.815, 0.961, spray) * mist;
	vec3 surf = mix(vec3(0.031, 0.39, 1.0), vec3(0.11, 0.94, 0.67), foam);
	vec3 color = mix(surf, vec3(0.89, 0.988, 1.0), clamp(lace, 0.0, 0.87)) * (lace + 0.61 * mist * foam);
	return Seam(line, 0.011, color, vec2(ripples - 0.5, -foam) * mist * 0.092);
}

// Each triangular pane has a hinge, depth and time of its own. The folds
// move with a continuous wavefront instead of all panes rotating in phase.
Seam prism_seam(vec2 p, float u, float px) {
	float unit = 0.1 + 0.126 * route.z;
	vec2 g = vec2(p.x - p.y * 0.57735, p.y * 1.1547) / unit;
	vec2 cell = floor(g);
	vec2 uv = fract(g);
	float upper = step(1.0, uv.x + uv.y);
	uv = mix(uv, 1.0 - uv, upper);
	float h = hash21(cell + 1.174 * upper + route.y * 17.18);
	float delay = 0.443 * p.x / extent.x + 0.56 * (h - 0.5);
	float f = smoothstep(-0.136, 0.136, 1.41 * (u - 0.5) - delay);
	float theta = PI * f;
	float edge = unit * min(min(uv.x, uv.y), 1.0 - uv.x - uv.y);
	float spec = sin(theta) * sin(theta);
	float d = cos(theta) * unit - sin(theta) * (0.47 - uv.y) * unit;
	float line = seam_line(edge, px) * (0.21 + 0.663 * h) + 0.86 * seam_line(d, px);
	vec3 dir = seam_spectrum(11.61 * h, u);
	vec3 gloss = mix(dir, vec3(1.0), 0.67 * spec) * (line + 0.29 * uv.x + 0.061) * spec;
	return Seam(d, px, gloss, (uv - 0.333) * unit * spec * 1.21);
}

// Unfolding silk, viewed from a pivot below the horizon.
Seam fan_seam(vec2 p, float u, float px) {
	vec2 q = vec2(p.x, 0.72 * extent.y - p.y);
	float a = atan(q.x, q.y + 0.00001);
	float r = length(q);
	float n = 14.0 + floor(13.0 * route.y);
	float blade = a * n;
	float rib = abs(fract(blade + 0.5) - 0.5);
	float sweep = a - (u - 0.5) * 4.13;
	float d = (sweep + 0.043 * sin(11.0 * r - 4.13 * u)) * r;
	float cover = smoothstep(-0.436, -0.18, sweep) * (1.0 - smoothstep(0.091, 0.34, sweep));
	float gold = 0.66 * seam_line(rib * r / n, px);
	float fold = 0.041 + 0.264 * abs(cos(blade * PI)) + 0.24 * rib;
	float curl = sin(12.5 * r + 0.61 * cos(17.1 * a - 0.77 * u));
	gold += 0.41 * seam_line(curl * 0.049, px);
	float spot = length(vec2(cos(9.0 * a + 4.11 * r), sin(19.3 * r)));
	gold += 0.27 * seam_line((spot - 0.314) * 0.037, px);
	vec3 paint = mix(vec3(0.874, 0.022, 0.041), vec3(0.471, 0.048, 0.43), route.z);
	vec3 silk = paint * fold + vec3(1.0, 0.621, 0.261) * gold;
	return Seam(d, 0.012, silk * cover + vec3(1.0, 0.773, 0.41) * seam_line(d, px), axis(a) * (rib - 0.5) * cover * 0.041);
}

// Dendrites of luminous ink. The front splits into islands, connected by
// hairline branches following the same distorted coordinate field.
Seam vein_seam(vec2 p, float u, float px) {
	vec2 field = p * (2.37 + 1.1 * route.y);
	float a = turbulence(field + vec2(0.476, -0.178) * u + 4.86 * route.z);
	float b = turbulence(field * 2.17 + 3.76 * a - 0.6 * u);
	float c = turbulence(field * 4.67 + 1.71 * b - a + vec2(0.7, 0.31) * u);
	float capillary = noise(field * 71.37 + 7.11 * c);
	float d = p.x / extent.x * 0.713 + (a - 0.5) * 0.57 + (b - 0.5) * 0.274;
	d += (c - 0.5) * 0.11 + (capillary - 0.5) * 0.011 - (u - 0.5) * 1.67;
	float gleam = 1.19 * seam_line(d, px);
	float veins = sin(c * 47.6 + b * 5.7 - 5.31 * u);
	gleam += (0.19 + 0.62 * max(veins, 0.0)) * exp(-abs(d) * 29.1);
	gleam += 0.49 * seam_line(veins * 0.036, px) * exp(-abs(d) * 13.27);
	vec3 ember = mix(vec3(0.21, 0.077, 1.0), vec3(1.0, 0.189, 0.026), smoothstep(-0.076, 0.076, d));
	ember = mix(ember, vec3(0.994, 0.839, 0.57), exp(-abs(d) * 137.3));
	return Seam(d, 0.007, ember * gleam, (vec2(a, b) - 0.5) * exp(-abs(d) * 19.6) * 0.127);
}

// Each sphere is an independently floating window with a shallow lens.
// The union of the windows eventually encloses the entire view.
Seam bubble_seam(vec2 p, float u, float px) {
	float unit = 0.216 + 0.187 * route.y;
	vec2 q = p / unit + vec2(0.051 * sin(7.91 * p.y - 4.71 * u), 1.16 * u);
	vec2 block = floor(q);
	vec2 local = fract(q) - 0.5;
	float d = 100.0;
	vec2 lens = vec2(0.0);
	float tint = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 offset = vec2(float(i), float(j));
			vec2 id = block + offset;
			float seed = hash21(id + route.z * 81.7);
			vec2 jitter = vec2(seed, hash21(17.2 * id + 0.396)) - 0.5;
			vec2 delta = local - offset - 0.437 * jitter;
			float delay = seed * 0.387 + 0.094 * cos(1.64 * id.y + route.y * 4.9);
			float size = -0.171 + smoothstep(delay, delay + 0.47, u) * (0.5 + 0.251 * seed);
			size += 0.82 * smoothstep(0.613, 0.976, u);
			float side = length(delta) - size;
			if (side < d) {
				d = side;
				tint = seed;
				lens = delta;
			}
		}
	}
	float radial = d * unit;
	float shine = dot(lens / max(0.001, length(lens)), vec2(-0.454, -0.891));
	float film = 0.49 + 0.51 * cos(radial * 231.0 + u * 14.73);
	vec3 iridescence = seam_spectrum(8.46 * tint + 6.61 * shine, u);
	vec3 rim = iridescence * (0.33 + 0.47 * film) * seam_line(radial, px);
	rim += vec3(1.0, 0.91, 0.791) * exp(-abs(radial + 0.011) * 253.1) * pow(max(0.0, shine), 13.0);
	vec2 refraction = -lens * unit * (0.176 + 0.216 * film) * exp(-abs(radial) * 16.7);
	return Seam(radial, 0.002, rim, refraction);
}

// Light runs along the limb of a planet crossing the lens. The sun peeks
// out near one edge, then breaks into a thin diffraction spike.
Seam eclipse_seam(vec2 p, float u, float px) {
	float r = length(extent) * 0.936;
	float rise = 0.21 * sin(PI * u) * (route.z - 0.5);
	vec2 center = vec2((u - 0.5) * (extent.x + 0.913) - r + 0.066, rise);
	vec2 q = p - center;
	float d = length(q) - r;
	float a = atan(q.y, q.x + 0.0001);
	float sidereal = a * 32.1 - 0.931 * u;
	float fire = turbulence(vec2(sidereal, d * 8.51) + 3.91 * route.y);
	float corona = exp(-abs(d) * (13.1 + 39.31 * fire));
	float filament = 0.51 + 0.49 * sin(32.2 * sidereal + fire * 14.11 + 9.1 * u);
	vec2 sun = q - axis(0.217 * sin(5.7 * u + route.z * TAU)) * r;
	float ray = exp(-abs(sun.x) * 4.35 - abs(sun.y) * 329.0);
	float glint = exp(-length(sun) * 41.17) * 2.67 + 0.83 * ray;
	vec3 light = mix(vec3(0.119, 0.46, 1.0), vec3(1.0, 0.386, 0.071), smoothstep(-0.016, 0.014, d));
	light *= (0.73 + fire) * seam_line(d, px) + corona * (0.141 + filament * fire);
	light += vec3(1.0, 0.79, 0.516) * glint;
	return Seam(d, 0.031, light, -q * (0.041 / r) * exp(-abs(d) * 21.0));
}

Seam slat_seam(vec2 p, float u, float px) {
	float tilt = 0.181 + 0.337 * route.z;
	float spacing = 0.058 + route.y * 0.129;
	float x = (p.x + tilt * p.y) / spacing;
	float index = floor(x);
	float seed = hash21(vec2(index, route.y * 15.3));
	float z = fract(x);
	float delay = 0.336 * (seed - 0.5) + 0.51 * (index * spacing) / (extent.x + tilt * extent.y);
	float f = smoothstep(-0.193, 0.193, (u - 0.5) * 1.39 - delay);
	float d = (z - 1.156 * f + 0.078) * spacing;
	float pulse = sin(PI * f);
	float ridge = seam_line(d, px) + 0.41 * seam_line(z * spacing, px);
	float glint = exp(-abs(p.y + (u - 0.5) * 1.47 + seed - 0.5) * 4.78);
	vec3 gold = mix(vec3(1.0, 0.697, 0.39), vec3(0.313, 0.604, 1.0), seed);
	vec3 specular = gold * pulse * (ridge * (0.2 + 1.34 * glint) + 0.173 * z * z * glint);
	return Seam(d, px, specular, vec2((0.5 - z) * spacing, (seed - 0.5) * 0.53) * pulse);
}

// Interpolate emitted light, not unassociated RGB. The outer overlay still
// protects application text after both the image and the rim are combined.
vec4 crossing_light(vec4 here, vec2 p, float px) {
	float u = route.x;
	vec2 point = p;
	if (route.y < 0.5) { point.x = -point.x; }
	Seam seam;
	if (portal == IRIS) { seam = iris_seam(point, u, px); }
	else if (portal == TIDAL) { seam = tidal_seam(point, u, px); }
	else if (portal == PRISMS) { seam = prism_seam(point, u, px); }
	else if (portal == PAPER) { seam = fan_seam(point, u, px); }
	else if (portal == VEINS) { seam = vein_seam(point, u, px); }
	else if (portal == LANTERNS) { seam = bubble_seam(point, u, px); }
	else if (portal == ECLIPSE_GATE) { seam = eclipse_seam(point, u, px); }
	else { seam = slat_seam(point, u, px); }
	float start = smoothstep(0.0, 0.081, u);
	float finish = smoothstep(0.919, 1.0, u);
	float fade = start * (1.0 - finish);
	float soft = max(seam.soft, px);
	float amount = mix((1.0 - smoothstep(-soft, soft, seam.distance)) * start, 1.0, finish);
	vec2 bend = vec2(route.y < 0.5 ? -seam.bend.x : seam.bend.x, seam.bend.y);
	vec2 at = 0.5 + (p + bend * fade) / extent;
	vec4 there = textureLod(beyond, at, 0.0);
	vec4 result = mix(vec4(here.rgb * here.a, here.a), vec4(there.rgb * there.a, there.a), amount);
	vec3 glow = max(vec3(0.0), seam.glow) * fade * (1.0 - smoothstep(0.0, 0.49, completion));
	vec3 light = 1.0 - exp(-glow * 1.47);
	float alpha = max(max(light.r, light.g), light.b);
	result.rgb = result.rgb * (1.0 - light) + light;
	result.a += (1.0 - result.a) * alpha;
	return vec4(result.rgb / max(0.0001, result.a), result.a);
}
