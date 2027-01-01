shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/origami_world/PaperLight.gdshaderinc"

uniform float aspect;
uniform float formed;
uniform float airborne;
uniform float progress;
uniform vec2 print_uv[23];
uniform vec3 projected[23];
uniform vec4 faces[30];
uniform vec4 screen_bounds;
uniform vec4 boxes[30];
uniform vec4 edges[90];
uniform vec3 normals[30];
uniform vec3 folds[30];

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise_line(float x) {
	float i = floor(x);
	return mix(hash(vec2(i)), hash(vec2(i + 1.0)), smoothstep(0.0, 1.0, fract(x)));
}

// Distant ridgelines pass more slowly than the ink wash in the foreground.
float mountain(float x, float y, float layer, float px) {
	x = 3.5 * x + layer * 23.0 + progress * (0.12 + 0.26 * layer);
	float crest = noise_line(x) + 0.33 * noise_line(x * 3.73);
	crest += 0.095 * noise_line(x * 15.1) + 0.036 * noise_line(x * 44.7);
	float dy = y - (0.31 + layer * 0.091 - 0.175 * crest);
	return smoothstep(-px, px, dy) * (0.55 + 0.45 * exp2(-dy * 11.0));
}

vec3 landscape(vec2 p, float px) {
	vec2 q = vec2(p.x / aspect, p.y);
	vec2 sun = p - vec2(-aspect * 0.29 + 0.048 * sin(progress * 6.283), -0.232);
	float radius = min(0.118, aspect * 0.16);
	float d = length(sun) / radius;
	float sky = smoothstep(-0.57, 0.37, q.y);
	vec3 color = day ? mix(vec3(0.77, 0.85, 0.96), vec3(1.0, 0.914, 0.815), sky)
			: mix(vec3(0.043, 0.053, 0.15), vec3(0.50, 0.50, 0.77), sky);
	color += (day ? vec3(0.16, 0.01, -0.05) : vec3(0.56, 0.265, 0.12)) * lobe(d * 0.68);
	vec3 disc = day ? vec3(1.0, 0.49, 0.30) : vec3(1.0, 0.92, 0.73);
	color = mix(color, disc, 1.0 - smoothstep(-px, px, (d - 1.0) * radius));
	color += (day ? 0.19 : 0.32) * disc * lobe((d - 1.115) * 105.0);
	vec2 breeze = p * vec2(1.1, 16.0) + vec2(progress * 0.65, 0.0);
	float vapour = noise_line(breeze.x + 21.0) + 0.35 * noise_line(breeze.x * 4.1);
	float mist = lobe(5.0 * (breeze.y + 2.45 - vapour)) + 0.45 * lobe(8.0 * (breeze.y + 2.8 - vapour));
	color = mix(color, vec3(1.0, 0.866, 0.73), mist * (day ? 0.41 : 0.23));
	if (q.y > 0.0) {
		vec3 ink = day ? vec3(0.30, 0.39, 0.54) : vec3(0.044, 0.079, 0.216);
		for (int i = 0; i < 3; i++) {
			float wash = mountain(p.x, p.y, float(i), px);
			color = mix(color, ink, wash * (0.40 + 0.24 * float(i)));
		}
	}
	vec2 grid = (p + vec2(0.19, 0.13) * progress) * 9.0;
	float seed = hash(floor(grid));
	float intensity = smoothstep(0.54, 1.0, seed) * (0.62 + 0.38 * sin(2.0 * fold_phase + seed * 33.0));
	vec2 cell = fract(grid) - 0.15 - 0.7 * vec2(hash(floor(grid) + 21.0), hash(floor(grid) + 8.0));
	cell += 0.08 * sin(fold_phase + vec2(7.0, 8.0) * seed);
	float sparkle = lobe(length(cell) * 94.0) + 0.16 * lobe(length(cell) * 17.0);
	color += intensity * sparkle * (day ? vec3(0.19, 0.015, -0.32) : vec3(1.0, 0.84, 0.52));
	return color - (day ? 0.10 : 0.19) * dot(q, q);
}

// Resolve the nearest layer and interpolate the original screen in
// perspective. The same equations also provide coverage along cut edges.
struct Hit {
	int face;
	vec3 weights;
	vec3 crease;
	float coverage;
	float depth;
};

float distance2(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	vec2 r = p - a;
	r -= d * clamp(dot(r, d) / max(0.0000001, dot(d, d)), 0.0, 1.0);
	return dot(r, r);
}

// At a silhouette or an overlapping fold, retain the second surface for
// the uncovered fraction of the pixel. No supersampling of the full frame.
Hit trace_paper(vec2 p, float px, out Hit under, out float silhouette) {
	Hit hit = Hit(-1, vec3(0.0), vec3(0.0), 0.0, -1.0);
	under = hit;
	silhouette = 0.01;
	if (any(lessThan(p, screen_bounds.xy - 0.1)) || any(greaterThan(p, screen_bounds.zw + 0.1))) {
		return hit;
	}
	vec3 ray = vec3(p, 1.0);
	for (int i = 0; i < 30; i++) {
		vec4 rect = boxes[i];
		vec2 margin = min(p - rect.xy, rect.zw - p);
		float box = min(margin.x, margin.y);
		if (box < -0.1) { continue; }
		vec4 a = edges[i * 3];
		vec4 b = edges[i * 3 + 1];
		vec4 c = edges[i * 3 + 2];
		vec3 dist = vec3(dot(ray, a.xyz), dot(ray, b.xyz), dot(ray, c.xyz));
		float edge = min(dist.x, min(dist.y, dist.z));
		if (edge < 0.0 && edge * edge < silhouette) {
			vec4 f = faces[i];
			vec2 v0 = projected[int(f.x)].xy;
			vec2 v1 = projected[int(f.y)].xy;
			vec2 v2 = projected[int(f.z)].xy;
			if (dist.x < 0.0) { silhouette = min(silhouette, distance2(p, v1, v2)); }
			if (dist.y < 0.0) { silhouette = min(silhouette, distance2(p, v2, v0)); }
			if (dist.z < 0.0) { silhouette = min(silhouette, distance2(p, v0, v1)); }
		}
		if (edge >= 0.0) { silhouette = 0.0; }
		if (edge < -0.68 * px || box < -0.68 * px) { continue; }
		vec3 w = max(dist * vec3(a.w, b.w, c.w), vec3(0.0));
		float z = w.x + w.y + w.z;
		if (z <= 0.0) { continue; }
		w /= z;
		if (edge < 0.0) {
			vec4 f = faces[i];
			vec3 inv = vec3(projected[int(f.x)].z, projected[int(f.y)].z, projected[int(f.z)].z);
			z = 1.0 / dot(w, 1.0 / inv);
		}
		if (z <= under.depth) { continue; }
		Hit layer = Hit(i, w, abs(dist), smoothstep(-0.68 * px, 0.68 * px, edge), z);
		if (z > hit.depth) {
			under = hit;
			hit = layer;
		} else {
			under = layer;
		}
	}
	return hit;
}

vec3 shade_paper(Hit hit, vec2 p, vec3 light, float px) {
	vec4 face = faces[hit.face];
	vec3 w = hit.weights;
	vec2 uv = print_uv[int(face.x)] * w.x + print_uv[int(face.y)] * w.y + print_uv[int(face.z)] * w.z;
	vec3 page = textureLod(ui, uv, formed * (0.74 + 0.45 * airborne)).rgb;
	vec3 normal = normals[hit.face];
	vec3 key = normalize(vec3(-0.54, -0.78, 0.48));
	float diffuse = clamp(0.465 + 0.68 * dot(normal, key), 0.0, 1.0);
	float rim = 1.0 - abs(normal.z);
	float spec = pow(max(0.0, dot(normal, normalize(key + vec3(0.0, 0.0, 1.0)))), 12.0);
	vec3 crease = hit.crease * hit.crease;
	float width = px * 0.69 + 0.00021;
	float line = visual_peak(folds[hit.face] / (1.0 + crease / (width * width)));
	float edge = visual_peak(folds[hit.face] / (1.0 + crease * 5200.0));
	float pulse = lobe((uv.x + uv.y - 0.8 - 0.84 * sin(fold_phase * 1.65)) * 6.0);
	vec3 gold = vec3(1.0, 0.68, 0.29);
	vec3 ivory = vec3(1.0, 0.969, 0.917);
	vec3 surface = mix(vec3(0.13, 0.09, 0.42), ivory, diffuse);
	surface += vec3(0.12, 0.035, -0.06) * normal.x;
	vec3 reflection = mix(vec3(0.35, 0.82, 1.0), vec3(1.0, 0.38, 0.24), smoothstep(-0.36, 0.36, p.x));
	surface += (reflection - vec3(0.40)) * 0.34 * formed;
	surface += light * (0.11 * rim + 0.075 * (1.0 - diffuse));
	if (face.w == 3.0) { surface *= 1.0 - 0.23 * formed; }
	if (face.w == 4.0) {
		surface = mix(surface, mix(vec3(0.45, 0.05, 0.095), vec3(1.0, 0.35, 0.185), diffuse), formed);
	}
	if (day) {
		surface *= vec3(0.79, 0.80, 0.838);
	}
	vec3 print_color = page * (day ? 0.615 + 0.335 * diffuse : 0.66 + 0.42 * diffuse);
	float finish = day ? 0.25 + 0.47 * formed : 0.12 + 0.585 * formed;
	vec3 lit = mix(print_color, surface, finish - (face.w == 2.0 ? 0.045 * formed : 0.0));
	float radius = length(uv - 0.5);
	float pocket = 1.0 - smoothstep(0.075, 0.49, radius);
	lit *= 1.0 - formed * pocket * (face.w == 0.0 ? 0.12 : 0.39);
	float sheen = lobe((dot(uv, vec2(0.9, 1.18)) - 1.05 + 0.45 * sin(2.6 * fold_phase)) * 8.0);
	float gloss = day ? 0.33 : 1.0;
	lit += gloss * formed * reflection * (0.31 * smoothstep(0.39, 0.72, radius) + 0.13 * sheen);
	lit += gloss * (0.14 * spec * ivory + 0.07 * rim * light);
	lit += formed * 0.020 * (hash(floor(uv * 1750.0)) - 0.5);
	if (day) {
		lit *= 1.0 - 0.23 * edge;
		lit = mix(lit, mix(vec3(0.38, 0.34, 0.47), vec3(0.98, 0.63, 0.33), formed), line * 0.56);
		lit += (0.15 + pulse * 0.5) * ivory * line;
	} else {
		lit *= 1.0 - 0.15 * edge;
		lit += mix(light, gold, formed) * edge * (0.16 + 0.18 * sheen);
		lit += (0.48 + pulse * (0.43 + 0.32 * charge)) * mix(light, vec3(1.0, 0.84, 0.59), formed) * line;
	}
	return mix(page, lit, fold_amount);
}

float glint(vec2 q, float px) {
	float spark = lobe(q.y / px) * lobe(q.x * 68.0) + lobe(q.x / px) * lobe(q.y * 108.0);
	float halo = lobe(length(q) * 68.0);
	return 0.54 * spark + 0.23 * halo + 0.62 * lobe(length(q) * 243.0);
}

void fragment() {
	vec2 p = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
	float px = SCREEN_PIXEL_SIZE.y;
	Hit under;
	float silhouette;
	Hit hit = trace_paper(p, px, under, silhouette);
	vec3 light = paper_light(p);
	vec3 color = vec3(0.0);
	if (hit.face >= 0) {
		color = shade_paper(hit, p, light, px);
		if (hit.coverage < 1.0 && under.face >= 0) {
			float coverage = min(1.0, hit.coverage + under.coverage);
			color = mix(shade_paper(under, p, light, px), color, hit.coverage / max(0.00001, coverage));
			hit.coverage = coverage;
		}
	}
	if (hit.coverage < 1.0) {
		float gap = sqrt(silhouette);
		gap /= max(0.01, 1.0 - smoothstep(0.038, 0.103, gap));
		vec3 bg = studio_light(p, aspect, light, gap * 2.3 + 0.052, gap, FRAGCOORD.xy);
		if (formed > 0.0) {
			vec3 sky = landscape(p, px);
			sky *= 1.0 - (day ? 0.17 : 0.22) * lobe(61.0 * gap);
			sky += vec3(1.0, 0.79, 0.49) * 0.19 * lobe(290.0 * gap);
			float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5;
			bg = mix(bg, sky + grain * 0.017, formed);
		}
		color = mix(bg, color, hit.coverage);
	}
	if (formed > 0.0) {
		float blink = 0.57 + 0.36 * sin(5.0 * fold_phase);
		float shine = glint(p - projected[10].xy, px) * blink + glint(p - projected[12].xy, px) * (1.0 - blink);
		shine += 0.68 * glint(p - projected[20].xy, px);
		color += formed * (day ? vec3(0.77, 0.38, 0.08) : vec3(1.0, 0.67, 0.27)) * shine;
	}
	COLOR = vec4(color, 1.0);
}
