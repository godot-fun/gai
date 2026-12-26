#include "LatticeSurface.gdshaderinc"
#include "LatticeLight.gdshaderinc"

uniform sampler2D folds : filter_linear, repeat_disable;
uniform float reasoning;
uniform float crest;
uniform bool completed;
uniform sampler2D grain_tile : filter_linear, repeat_enable;

// Reserve headroom for light from several underlying folds.
// In the compatibility renderer, blend_add also multiplies alpha by itself.
const float LAYER_SCALE = 0.25;

varying vec3 point;
varying vec3 normal;
varying vec3 warp;
varying vec4 lines;
varying float yarn_density;
varying float row;
varying float panel_layer;
varying vec2 pulse;

// Measure both axes after the cursor and tool waves bend the cloth.
// The reflected highlight then moves with the deformation and shadow.
vec3 sample_cloth(float u, float v, int layer) {
	vec3 p = fabric(u, v, layer);
	vec2 ignored;
	return bent_position(project(p, ignored), p.z);
}

void vertex() {
	float u = UV.x;
	float v = panel_row(UV.y, INSTANCE_ID);
	row = v;
	lines = fabric_crease(u, v);
	int layer = INSTANCE_ID / 2;
	panel_layer = float(layer);
	vec3 p = fabric(u, v, layer);
	vec2 wave;
	vec2 pos = project(p, wave);
	POSITION = clip_point(pos / resolution, p.z);
	point = bent_position(pos, p.z);
	pulse = wave;
	const float DU = 0.0006;
	const float DV = 0.001;
	vec3 tangent = sample_cloth(u + DU, v, layer) - point;
	vec3 across = (sample_cloth(u, v + sign(v) * DV, layer) - point) * sign(v);
	vec3 n = cross(tangent, across);
	yarn_density = stretch_density(length(n) / (DU * DV));
	warp = tangent / max(0.0000001, length(tangent));
	normal = n / max(0.000000001, length(n));
}

// One dye follows the active accent. Turning a fold over reveals a second
// colour, while the pair of crossing ribbons have visibly different faces.
vec3 spectrum(float blue, float gold, float v, float a, float face) {
	vec3 deep = mix(cool_tint, iris_tint, 0.07 + 0.61 * forms.z);
	vec3 front = mix(base_tint, cool_tint, 0.18);
	vec3 hue = mix(front, deep, blue);
	float dye = mix(smoothstep(-0.28, 0.22, v), face, smoothstep(0.06, 0.54, forms.y));
	vec3 vermilion = mix(vec3(0.93, 0.035, 0.22), vec3(1.0, 0.47, 0.22), 0.52 + 0.42 * sin(5.5 * v + 0.62 * sin(a)));
	vec3 weave = mix(mix(front, cool_tint, 0.44 + 0.33 * cos(6.2 * v)), vermilion, dye);
	hue = mix(hue, weave, forms.y);
	// Pass through saturated violet as the coral hem cools to blue.
	float turnover = 4.0 * forms.y * (1.0 - forms.y) * dye;
	vec3 shift_dye = mix(iris_tint, petal_tint, smoothstep(0.03, 0.74, forms.y));
	hue = mix(hue, shift_dye, 1.0 - pow(max(0.0, 1.0 - turnover), 2.3));
	hue = mix(hue, cool_tint, 0.56 * smoothstep(0.42, 0.81, forms.z) * turnover);
	vec3 blush = mix(iris_tint, petal_tint, smoothstep(-0.84, 0.6, v + 0.25 * sin(a - flow)));
	float shift = forms.w + forms.z * forms.w * (panel_layer - 1.0);
	vec3 violet = mix(iris_tint, petal_tint, 0.23);
	hue = mix(hue, violet, smoothstep(0.0, 0.51, shift));
	hue = mix(hue, blush, smoothstep(0.31, 1.0, shift));
	float fan = 4.0 * forms.w * forms.x;
	vec3 pleats = mix(iris_tint, mix(petal_tint, base_tint, smoothstep(0.27, 0.57, forms.x)), blue);
	hue = mix(hue, pleats, fan);
	return mix(hue, silk_tint, gold * (1.0 - turnover) * (1.0 - 0.87 * forms.z - 0.93 * forms.y));
}

// Keep bilinear samples inside one tile. At the silhouette, recover the
// depth of the covered part of the texel before comparing the two folds.
vec3 read_fold(vec2 uv, float tile) {
	vec2 inset = vec2(1.5, 0.5) / vec2(textureSize(folds, 0));
	uv = clamp(uv, inset, 1.0 - inset);
	vec4 data = textureLod(folds, vec2((uv.x + tile) / 3.0, uv.y), 0.0);
	vec2 surface = data.rb / max(data.a, 0.001);
	return vec3((surface.x - 0.5) / DEPTH_SCALE, data.g, surface.y * 2.0 - 1.0);
}

// Estimate the gap between a caster and the local tangent plane. The
// correction fades at grazing angles where the slope becomes singular.
float shadow_radius(vec3 p, vec2 light, vec2 step_uv, vec2 gradient) {
	float gap = 0.0;
	float weight = 0.0;
	vec2 d = vec2(0.017, 0.009);
	for (int i = 0; i < 4; i++) {
		vec3 sample_point = read_fold(light + d * step_uv, 0.0);
		float z = sample_point.x - p.z + dot(d, gradient);
		float blocker = sample_point.y * smoothstep(0.017, 0.083, z);
		gap += blocker * z;
		weight += blocker;
		d = vec2(-d.y, d.x);
	}
	return 0.014 + 0.072 * smoothstep(0.02, 0.49, gap / (0.23 + weight));
}

// The penumbra broadens as the two layers separate. The contact shadow
// and reflected colour fall away much sooner than the projected shadow.
vec4 occlusion(vec3 p, vec2 screen, vec3 surface, float facing) {
	vec2 light = shadow_uv(p);
	vec2 extent = resolution / min(resolution.x, resolution.y);
	vec2 key_step = 1.0 / (extent + vec2(0.58));
	float slope = dot(surface, vec3(LIGHT_SLOPE, 1.0));
	vec2 gradient = surface.xy * (slope / (0.075 + slope * slope));
	float grazing = 1.0 - min(1.0, abs(slope));
	float radius = shadow_radius(p, light, key_step, gradient);
	float bias = 0.009 + 0.017 * grazing;
	// Projected shadow, nearby folds, dye bounce, distance to backing.
	vec4 visibility = vec4(0.0);
	vec2 pixel = floor(screen * resolution);
	float angle = TAU * fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.005838))));
	vec2 d = vec2(cos(angle), sin(angle));
	mat2 turn = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
	for (int i = 0; i < 12; i++) {
		float r = (float(i) + 0.5) / 12.0;
		float span = radius * r;
		vec2 offset = d * span;
		vec3 cast = read_fold(light + offset * key_step, 0.0);
		float gap = cast.x - p.z + dot(offset, gradient);
		float start = bias + span * (0.24 + 0.94 * grazing);
		float block = cast.y * smoothstep(start, start + 0.047 + span, gap);
		visibility.x += block;
		visibility.z += block * (0.78 - 0.56 * smoothstep(0.06, 0.52, gap)) * smoothstep(0.0, 0.052, -row * cast.z);

		float reach = 0.003 + 0.084 * r * r;
		vec3 top = read_fold(screen + (d + 0.66 * LIGHT_SLOPE) * reach / extent, 1.0);
		float depth = top.x - p.z;
		float limit = 0.011 + 0.022 * (1.0 - facing) + reach * (1.91 - 1.53 * facing);
		float cover = top.y * smoothstep(limit, limit + 0.067, depth);
		float close = 1.0 - smoothstep(0.085, 0.58, depth);
		visibility.y += cover * (0.27 + 0.73 * close);
		visibility.z += cover * close * smoothstep(0.0, 0.052, -row * top.z);

		vec3 back = read_fold(screen + d * (0.003 + 0.023 * r) / extent, 2.0);
		visibility.w += back.y * smoothstep(0.025, 0.53, p.z - back.x);
		d = turn * d;
	}
	return visibility / 12.0;
}

float highlight(float u, float v) {
	float distance_along = u + 0.069 * sin(3.8 * v) - (1.36 * crest - 0.18);
	float around = fract(distance_along + 0.5) - 0.5;
	float wave = mix(bell(12.0 * distance_along), bell(12.0 * around), forms.z + forms.w);
	return wave * smoothstep(0.0, 0.082, min(crest, 1.0 - crest));
}

float calligraphy(float u) {
	return bell((elapsed - 0.08 - u * 0.44) * 3.9);
}

float finish_light(float u) {
	return completed ? bell((finish_path(u) - (release * 2.0 - 0.06)) * 6.9) * smoothstep(0.0, 0.11, release) : 0.0;
}

// The R8 tile is sampled with different orientations at each octave.
float grain_at(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(grain_tile, (cell + f + 0.5) / 128.0, 0.0).r;
}

float turbulence(vec2 p) {
	mat2 twist = mat2(vec2(1.72, 1.21), vec2(-1.21, 1.72));
	float n = grain_at(p) * 0.52;
	p = twist * p + 13.0;
	n += grain_at(p) * 0.27;
	p = twist * p + 27.0;
	n += grain_at(p) * 0.14;
	return n + grain_at(twist * p) * 0.07;
}

// A gold cord and its two fine companions. Keep a subpixel thread's energy
// proportional to its width, even as a pleat turns towards the viewer.
float braid(float dist, float width, float pixel) {
	float footprint = max(pixel, 0.0001);
	float band = max(0.0, min(dist + 0.5 * footprint, width) - max(dist - 0.5 * footprint, -width));
	return band / footprint;
}

// The selvedge is woven into both outer hems and the two edges that
// part at the seam. All motifs close after an integer number of repeats.
vec3 embroidery(float a, float v, float glimmer, float lighting, out float amount) {
	float far_edge = 1.0 - abs(v);
	float inner = panel_layer == 1.0 ? 1.0 : smoothstep(0.08, 0.58, forms.y);
	float seam = mix(far_edge, min(far_edge, abs(v)), inner);
	float airy = 1.0 - smoothstep(0.0, 0.6, forms.z + forms.w);
	float thread = braid(seam - 0.002, 0.0015, fwidth(seam));
	seam -= airy * mix(0.145, 0.065, inner);
	float width = fwidth(seam);
	float angle = 21.0 * a + 1.67 * sin(3.0 * a);
	float scroll = 0.019 * sin(angle);
	float stem = 0.071 + 0.012 * sin(6.0 * a);
	float rim = braid(seam - 0.006, 0.0048, width);
	float border = braid(seam - 0.026, 0.0025, width);
	float plait = braid(seam - stem - scroll, 0.003, fwidth(seam - stem - scroll));
	plait += braid(seam - stem + scroll, 0.002, fwidth(seam - stem + scroll));
	float petal = length(vec2(0.025 * sin(angle + 1.24), (seam - stem) * 1.5));
	float bud = braid(petal, 0.009, fwidth(petal));
	float shine = 0.5 + 0.5 * sin(307.0 * a + 83.0 * seam);
	shine = mix(shine, 0.5, smoothstep(1.0, 3.0, fwidth(307.0 * a)));
	float leaf = 0.66 * plait + 0.76 * bud;
	float gold = (0.76 * rim + 0.57 * border + (0.68 - 0.26 * forms.w) * leaf) * (1.0 - 0.48 * airy) + 0.37 * airy * thread;
	float fan = smoothstep(0.14, 0.47, forms.x) * smoothstep(0.28, 0.5, forms.w);
	float rib = sin(3.5 * a + 0.145 * sin(v * 2.0));
	float sticks = braid(rib, 0.018, fwidth(rib));
	float band = braid(seam - 0.123 - 0.017 * cos(7.0 * a), 0.0021, fwidth(seam));
	float end = min(a, TAU - a);
	float edging = braid(end - 0.011, 0.009, fwidth(a)) + 0.56 * braid(end - 0.051, 0.004, fwidth(a));
	gold += fan * (0.74 * sticks + 0.58 * band + edging);
	float strength = (0.243 + 0.46 * lighting + 1.46 * glimmer) * (0.68 + shine * 0.62);
	vec3 metal = mix(vec3(1.0, 0.55, 0.125), vec3(1.0, 0.94, 0.67), smoothstep(0.18, 1.12, strength));
	float flash = smoothstep(0.14, 0.86, glimmer + 0.33 * lighting);
	amount = clamp(gold * (0.71 - 0.27 * airy + 0.44 * flash), 0.0, 1.0);
	return metal * (0.29 + 0.87 * strength);
}

// Anisotropic reflection. A satin float scatters light much farther
// across its fibres than along them. Weft and warp exchange directions.
float sheen_lobe(vec3 h, vec3 n, vec3 along, vec3 across, vec2 roughness) {
	vec2 slope = vec2(dot(h, along), dot(h, across)) / roughness;
	float cos_h = max(0.08, dot(n, h));
	return exp(-dot(slope, slope) / (cos_h * cos_h));
}

float fine_yarn(float coord) {
	float width = fwidth(coord);
	return sin(TAU * coord) * (1.0 - smoothstep(0.28, 0.82, width));
}

// The two directional thread pitches are locked to the cloth. The
// five-pick satin repeat and fine fibre relief fade at the pixel limit.
vec3 yarn_detail(float u, float v, float fold) {
	vec2 uv = vec2(720.0 * u, 139.0 * v + 0.41 * fold);
	vec2 footprint = fwidth(uv);
	float pick = fine_yarn(uv.x + 0.17 * sin(TAU * uv.y * 0.2));
	float end = fine_yarn(uv.y);
	float cross_over = 0.5 + 0.5 * fine_yarn((uv.x - 2.0 * uv.y) * 0.2);
	float stitch = smoothstep(0.69, 0.998, cross_over);
	float slub = grain_at(vec2(381.0 * v + fold, 24.0 * cos(TAU * u) + 12.0 * sin(TAU * u))) - 0.5;
	slub *= 1.0 - smoothstep(1.4, 4.7, footprint.y * 3.4);
	float nap = grain_at(vec2(123.0 * v, 5.0 * cos(TAU * u))) - 0.5;
	nap *= 1.0 - smoothstep(0.72, 1.9, footprint.y);
	float threads = mix(0.067 * end + 0.019 * pick, 0.073 * pick - 0.024 * end, stitch);
	return vec3(threads + 0.15 * nap + 0.19 * slub, 0.021 * end + 0.065 * nap, 0.012 * pick);
}

// Staggered waves of reversed satin. Switching the float direction
// reveals the brocade only when an oblique highlight crosses it.
float damask(float u, float v) {
	vec2 q = vec2(14.0 * u, v * 3.4 + 0.086 * sin(4.0 * TAU * u));
	vec2 f = fract(q) - 0.5;
	vec2 g = fract(q + 0.5) - 0.5;
	float d1 = length(f * vec2(1.0, 1.12));
	float d2 = length(g * vec2(1.0, 1.12));
	float arc = min(f.y < 0.0 ? 0.5 : d1, g.y < 0.0 ? 0.5 : d2);
	float band = 0.5 + 0.5 * cos(arc * 41.0);
	float mask = 1.0 - smoothstep(0.318, 0.36, arc);
	return mask * band * (1.0 - smoothstep(0.032, 0.093, length(fwidth(q))));
}

float cloth_coverage(float u) {
	return write_on(u) * hem(u, panel_layer) * (1.0 - unravel(u));
}

struct SilkLight {
	vec3 color;
	float opacity;
	vec3 filter_color;
	float diffusion;
};

// Both faces see the same yarns and lights. The front pass also needs
// the dye and the distance over which to soften the transmitted image.
SilkLight shade_silk(float u, vec2 screen, float coverage, bool underneath) {
	float v = row;
	float a = TAU * u;
	float edge = sheer_edge(v, panel_layer);
	float gauze = edge * (0.43 + 0.77 * lines.w);
	vec3 view = normalize(vec3(0.0, 0.0, 2.25) - point);
	vec3 surface = normalize(normal);
	vec3 n = surface;
	vec3 yarn = normalize(warp);
	vec3 weft = normalize(cross(n, yarn));
	vec3 key = normalize(vec3(LIGHT_SLOPE, 1.0));
	vec3 fill = normalize(vec3(0.94, 0.23, 0.36));
	vec3 back = normalize(vec3(-0.12, 0.86, -0.52));
	vec3 rim_light = normalize(vec3(-0.37, -0.8, -0.46));

	// Keep woven detail fixed in the fabric. The highlights move with
	// the normals, never by scrolling the weave underneath the light.
	float fold = turbulence(vec2(9.0 * v + 0.46 * sin(2.0 * a), 1.77 * cos(a) + 2.0 * sin(a)));
	vec3 yarns = yarn_detail(u, v, fold);
	float brocade = damask(u, v);
	// Curved groups of secondary folds taper to a point and branch off
	// the main crease. Fade each frequency at the pixel limit.
	float axis = lines.x + 0.74 * sin(0.37 * lines.y) + 2.3 * fold;
	float knot = 0.5 + 0.5 * sin(0.41 * axis - 0.21 * lines.y + 5.7 * fold);
	float wisp = fine_yarn((1.61 * axis - 0.23 * lines.y + 0.91 * sin(lines.y)) / TAU);
	float rib = fine_yarn((2.98 * axis - 0.47 * lines.y + 4.8 * fold) / TAU);
	float gathered = fine_yarn((4.25 * lines.y + 0.62 * sin(axis) + 5.1 * fold) / TAU);
	float crimp = (0.081 + 0.116 * knot) * wisp + 0.18 * knot * rib + (0.138 - 0.09 * knot) * gathered;
	crimp *= lines.z * (0.51 + 0.47 * yarn_density);
	n = normalize(n + weft * (crimp + yarns.y) + yarn * (0.041 * lines.z * rib + yarns.z));
	// Re-orthogonalize the yarn frame after lifting the weft. The lobes
	// then respond to fine creases as well as the large-scale folds.
	yarn = normalize(yarn - n * dot(n, yarn));
	weft = cross(n, yarn);
	float side = dot(n, view);
	n *= side < 0.0 ? -1.0 : 1.0;
	float facing = clamp(abs(side), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 3.1);
	float ndl = dot(n, key);
	float direct = max(0.0, ndl);
	vec4 shadow = occlusion(point, screen, surface, abs(dot(surface, view)));
	float lit = 1.0 - 0.84 * shadow.x;
	float contact = 1.0 - (underneath ? 0.14 : 0.52) * smoothstep(0.0, 0.62, shadow.y);
	float bounced = max(0.0, dot(n, fill));
	float reverse = 1.0 - smoothstep(-0.1, 0.1, side);
	float skylight = 0.5 - n.y * 0.5;
	float body = 0.047 + 0.060 * skylight + 0.118 * bounced;
	body += lit * (0.428 * pow(direct, 0.76) + 0.19 * max(-ndl, 0.0));
	body *= (0.95 - 0.14 * reverse) * (0.94 + 0.12 * fold + 0.58 * yarns.x);
	float glint = sheen_lobe(normalize(view + key), n, yarn, weft, vec2(0.313, 0.665));
	float silk = sheen_lobe(normalize(view + fill), n, yarn, weft, vec2(0.296, 0.546));
	float trim = sheen_lobe(normalize(view + back), n, yarn, weft, vec2(0.267, 0.67));
	float glimmer = (0.63 * glint * lit + 0.386 * silk + 0.471 * trim) * (1.0 - 0.37 * reverse);
	float reverse_satin = sheen_lobe(normalize(view + key), n, weft, yarn, vec2(0.37, 0.58));
	glimmer += brocade * (0.136 * lit * reverse_satin - 0.19 * glimmer);
	body *= 1.0 + 0.083 * brocade;
	float lustre = pow(max(0.0, 1.0 - abs(dot(normalize(key + view), yarn))), 8.0);
	glimmer += 0.20 * lustre * lit * direct + 0.127 * grazing;
	glimmer *= 1.0 + 0.96 * yarns.x;
	glimmer += 0.11 * (1.0 - facing) * (0.32 + lit * 0.68);

	float blue = 1.0 - smoothstep(-0.93, 0.37, v + 0.24 * cos(a * 2.0) - 0.23 * reasoning);
	float amber = 0.48 * smoothstep(0.72, 1.0, v + 0.095 * sin(a + 3.3 * fold));
	vec3 dye = spectrum(blue, amber, v, a, step(0.0, v));
	dye /= max(0.18, max(dye.r, max(dye.g, dye.b)));
	dye = pow(max(dye, vec3(0.0)), vec3(1.25));
	float gleam = min(1.0, finish_light(u) + calligraphy(u));
	dye = mix(dye, error_tint, pulse.y);
	dye = mix(dye, silk_tint, 0.86 * gleam);
	float crest_light = 0.085 * highlight(u, v) + 0.24 * gleam + 0.18 * pulse.x;
	vec3 tint = mix(sqrt(dye), vec3(1.0, 0.974, 0.9), 0.22 + 0.43 * smoothstep(0.15, 0.60, glimmer));
	// Optical thickness grows on a slant and falls away in the sheer
	// borders. A specular reflection can still travel along a thin yarn.
	float compression = 0.5 + 0.5 * sin(axis + 0.72 * wisp);
	float weave = 0.24 + 1.09 * fold + 0.62 * yarns.x + 0.14 * brocade;
	weave += 0.47 * lines.z * compression + 0.09 * crimp;
	float opacity = silk_opacity(edge, facing, yarn_density * max(0.32, weave));
	float shine = smoothstep(0.08, 0.76, glimmer);
	// A taut selvedge passes the other ribbon's colour even at a
	// highlight. Fine backlit fibres still scatter a soft, narrow glint.
	float backlit = abs(dot(n, back));
	float silk_edge = gauze * (0.29 + 0.71 * backlit) * (0.39 + 0.61 * lustre);
	vec3 fuzz = mix(sqrt(dye), tint, 0.51) * silk_edge * (0.106 + 0.167 * glimmer) * contact;
	opacity *= 1.0 - 0.22 * gauze;
	shine *= 1.0 - 0.41 * gauze;
	float transmittance = (1.0 - opacity) * (1.0 - 0.32 * shine);
	float depth = smoothstep(-0.25, 0.18, point.z);
	float shade = contact * (0.80 + 0.31 * depth) * (0.82 + 0.18 * lit);
	vec3 reflection = v < 0.0 ? vec3(1.0, 0.28, 0.14) : mix(base_tint, cool_tint, 0.59);
	vec3 cloth = dye * body * (1.08 + 0.09 * energy) + tint * (glimmer + crest_light);
	cloth += 0.12 * grazing * sqrt(dye) + 0.031 * edge * dye;
	float bounce = forms.y * shadow.z * (0.28 + 0.42 * (1.0 - facing));
	cloth = cloth * shade + bounce * reflection * mix(vec3(1.0), sqrt(dye), 0.32);
	float rim = sheen_lobe(normalize(view + rim_light), n, yarn, weft, vec2(0.39, 0.62));
	float light_path = 0.34 + 0.85 * edge + 0.37 * shadow.w;
	cloth += (0.62 * rim + 0.17 * grazing + 0.059 * edge) * light_path * tint * contact;
	// The metal thread is denser than the silk it crosses. Its highlights
	// stay fine and warm even on the most transparent part of the hem.
	float thread;
	vec3 gilt = embroidery(a, v, glimmer, lit * direct + 0.3 * bounced, thread) * shade;
	vec3 light;
	if (night) {
		vec3 scatter = (0.33 * glimmer + 0.61 * crest_light + 0.18 * grazing) * tint;
		scatter += 0.081 * dye * lit + 0.021 * sqrt(dye) + 0.35 * bounce * reflection;
		scatter *= (0.55 + 0.45 * contact) * (1.0 - 0.55 * edge);
		light = mix(cloth, scatter, transmittance) + fuzz;
	} else {
		vec3 ink = 0.97 * (1.0 - pow(clamp(cloth + fuzz, vec3(0.0), vec3(1.0)), vec3(0.81)));
		light = ink * (1.0 - transmittance) + ink * silk_edge * 0.065;
		gilt = 0.81 * (1.0 - clamp(gilt, vec3(0.0), vec3(1.0)));
	}
	light = mix(light, gilt, thread);
	transmittance *= 1.0 - thread;
	vec3 filter_color = night ? mix(vec3(1.0), sqrt(dye), 0.51 * opacity) : vec3(1.0);
	return SilkLight(light * coverage, (1.0 - transmittance) * coverage, filter_color, shadow.w);
}
