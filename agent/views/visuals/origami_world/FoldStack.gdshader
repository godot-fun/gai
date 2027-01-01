shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/origami_world/PaperLight.gdshaderinc"

uniform vec2 extent;
uniform vec3 block;
uniform float layers;
uniform vec4 front_print;
uniform vec4 back_print;
uniform vec2 crease;
uniform vec2 crease_memory;
uniform vec4 imprints;
uniform float progress;
uniform float bend;
uniform mat3 swing;
uniform vec3 center;
uniform vec2 outline[12];

struct StackHit {
	vec3 point;
	float t;
	float face;
	float side;
};

// Intersect the actual thickness, then clip at the crease. Both halves
// share one hinge on the outer surface, even on a diagonal turn.
StackHit trace_half(vec3 eye, vec3 ray, float side) {
	vec3 inv = 1.0 / mix(ray, vec3(0.000001), lessThan(abs(ray), vec3(0.000001)));
	vec3 middle = -eye * inv;
	vec3 span = block * abs(inv);
	vec3 lo = middle - span;
	vec3 hi = middle + span;
	float enter = max(lo.x, max(lo.y, lo.z));
	float leave = min(hi.x, min(hi.y, hi.z));
	float d = side * dot(eye.xy, crease);
	float v = side * dot(ray.xy, crease);
	if (v > 0.000001) {
		enter = max(enter, -d / v);
	} else if (v < -0.000001) {
		leave = min(leave, -d / v);
	} else if (d < 0.0) {
		leave = -1.0;
	}
	if (enter > leave + 0.000001 || enter <= 0.0) {
		return StackHit(vec3(0.0), 100.0, 0.0, 0.0);
	}
	return StackHit(eye + ray * enter, enter, enter == lo.z ? -sign(ray.z) : 0.0, side);
}

StackHit trace_stack(vec2 p) {
	mat3 inv = transpose(orientation);
	vec3 eye = center + inv * vec3(0.0, 0.0, camera.w);
	vec3 ray = inv * vec3(p, -camera.w);
	vec3 pivot = vec3(0.0, 0.0, bend * block.z);
	StackHit fixed_hit = trace_half(eye, ray, -1.0);
	StackHit moving_hit = trace_half(pivot + transpose(swing) * (eye - pivot), transpose(swing) * ray, 1.0);
	if (moving_hit.t < fixed_hit.t) { return moving_hit; }
	return fixed_hit;
}

vec3 studio(vec2 p, vec3 light, vec2 frag) {
	float nearest = 8.0;
	float shadow = 8.0;
	for (int i = 0; i < 2; i++) {
		float shade = 8.0;
		bool inside = true;
		vec2 a = outline[i * 6 + 5];
		for (int j = 0; j < 6; j++) {
			vec2 b = outline[i * 6 + j];
			vec2 line = b - a;
			vec2 vector = line / max(0.000001, dot(line, line));
			vec2 q = p - a;
			vec2 gap = q - line * clamp(dot(q, vector), 0.0, 1.0);
			nearest = min(nearest, dot(gap, gap));
			q -= vec2(0.03, 0.127);
			inside = inside && line.x * q.y >= line.y * q.x;
			gap = q - line * clamp(dot(q, vector), 0.0, 1.0);
			shade = min(shade, dot(gap, gap));
			a = b;
		}
		shadow = min(shadow, inside ? 0.0 : shade);
	}
	return studio_light(p, extent.x, light, sqrt(shadow), sqrt(nearest) * camera.z, frag);
}

// The opposite half blocks a soft key light. Transform the shadow ray
// into its local coordinates so the penumbra follows the turning edge.
float cast_shadow(StackHit hit, vec3 ray) {
	vec3 pivot = vec3(0.0, 0.0, bend * block.z);
	mat3 relative = hit.side > 0.0 ? swing : transpose(swing);
	vec3 pos = pivot + relative * (hit.point - pivot);
	vec3 dir = relative * ray;
	if (abs(dir.z) < 0.0001) { return 0.0; }
	float t = (-sign(dir.z) * block.z - pos.z) / dir.z;
	if (t < 0.0) { return 0.0; }
	vec2 q = pos.xy + dir.xy * t;
	vec2 edge = block.xy - abs(q);
	float gap = min(min(edge.x, edge.y), -hit.side * dot(crease, q));
	float blur = 0.001 + 0.28 * t;
	return smoothstep(-blur, blur, gap) * smoothstep(0.0, 0.15, abs(dir.z)) * exp2(-1.3 * t);
}

// Fade the fine stripes into a single rim when a layer projects to less
// than two pixels. This avoids crawling bands as the stack turns edge-on.
float page_edges(StackHit hit, mat3 rotation, vec2 p, float px) {
	vec2 dist = block.xy - abs(hit.point.xy);
	vec2 tangent = dist.x < dist.y ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	if (abs(dot(crease, hit.point.xy)) < min(dist.x, dist.y)) { tangent = vec2(-crease.y, crease.x); }
	vec3 along = rotation * vec3(tangent, 0.0);
	vec2 a = along.xy + p * (along.z / camera.w);
	vec2 b = rotation[2].xy + p * (rotation[2].z / camera.w);
	float stretch = abs(a.x * b.y - a.y * b.x) / max(0.00001, length(a));
	float period = 2.0 * block.z * stretch * camera.z / (hit.t * px * layers);
	float layer = layers * (0.5 + 0.5 * hit.point.z / block.z);
	float stripe = 0.5 - 0.5 * cos(TAU * layer);
	return mix(0.43, 0.08 + 0.85 * stripe * stripe, smoothstep(1.15, 4.6, period));
}

vec3 shade_stack(StackHit hit, vec2 p, vec3 light, float px, bool tall) {
	mat3 rotation = hit.side > 0.0 ? orientation * swing : orientation;
	vec3 gold = vec3(1.0, 0.64, 0.24);
	float scan = p.x + p.y * 0.36 - sin(fold_phase) * 0.73;
	vec3 foil = mix(light, gold, lobe(9.0 * scan));
	if (hit.face == 0.0) {
		float glint = page_edges(hit, rotation, p, px);
		return mix(day ? vec3(0.43, 0.49, 0.60) : 0.29 * foil, 0.56 * foil + vec3(0.51), glint);
	}

	vec4 print_map = hit.face > 0.0 ? front_print : back_print;
	vec2 source = hit.point.xy * print_map.zw + print_map.xy;
	vec2 uv = source / extent + 0.5;
	if (tall) { uv = uv.yx; }
	vec3 n = rotation[2] * hit.face;
	float facing = abs(dot(n, normalize(vec3(p, -camera.w))));
	float lod = clamp(-log2(max(0.01, facing * camera.z / hit.t)) * 0.62, 0.0, 2.6);
	vec4 ink = protected_ui(uv);
	vec3 page = mix(ink.rgb, textureLod(ui, uv, lod).rgb, 0.85 * fold_amount);
	vec3 key = normalize(vec3(-0.52, -0.64, 0.94));
	float sun = dot(n, key);
	float shade = cast_shadow(hit, transpose(rotation) * key);
	float backside = step(hit.face * print_map.z * print_map.w, 0.0);
	float mask = 1.0 - ink.a * (0.44 - 0.36 * backside);
	page = mix(page, paper.rgb, 0.51 * backside);
	float spec = lobe((n.x + p.x * 0.47 - 0.36 * cos(fold_phase)) * 4.0);

	// Measure edge widths after projection. Let the inner valley darken as
	// the pages approach, then make the closed spine a new outside edge.
	vec2 dx = rotation[0].xy + p * (rotation[0].z / camera.w);
	vec2 dy = rotation[1].xy + p * (rotation[1].z / camera.w);
	float det = abs(dx.x * dy.y - dx.y * dy.x);
	vec3 ratio = camera.z * det / max(vec3(0.001), hit.t * vec3(length(dy), length(dx), length(crease.x * dy - crease.y * dx)));
	ratio = max(ratio, vec3(0.13));
	vec2 rim = (block.xy - abs(hit.point.xy)) * ratio.xy;
	float hinge = abs(dot(crease, hit.point.xy)) * ratio.z;
	float edge = min(rim.x, rim.y);
	float outside = smoothstep(0.0, 0.50, progress) * step(hit.face * bend, 0.0);
	float valley = smoothstep(0.0, 0.62, progress) * step(0.0, hit.face * bend);
	float crease_light = lobe(hinge / (px * 1.4)) + 0.3 * lobe(hinge / 0.008);
	edge = min(edge, hinge + (1.0 - outside) * 0.5);
	float line = 0.81 * lobe(edge / (px * 1.4)) + 0.23 * lobe(edge / 0.006);
	float corner = lobe(max(rim.x, rim.y) / 0.013);
	corner = max(corner, outside * lobe(max(hinge, min(rim.x, rim.y)) / 0.013));
	float shine = (0.52 + 0.47 * charge) * lobe(scan * 38.0) * lobe(edge / 0.008);
	float reflection = 0.054 + 0.12 * sun + 0.16 * spec + 0.10 * (1.0 - facing);
	float shadow = min(0.86, shade * 0.73 + 0.68 * valley * exp2(-hinge * 14.0));
	float silk = lobe((dot(n, normalize(vec3(-p, camera.w))) + p.x * 0.31 + p.y * 0.72 - 0.87) * 5.0);
	vec3 result = page;
	if (day) {
		result = page * mix(vec3(1.0), foil, 0.16 + 0.19 * backside);
		result *= 0.83 + 0.17 * sun - 0.43 * shadow;
		result += 0.085 * spec + 0.10 * backside;
		result += mask * (0.58 * line + 0.27 * shine * gold + 0.23 * corner);
		result -= valley * crease_light * 0.16;
	} else {
		result *= 0.93 + 0.25 * sun - 0.21 * backside;
		result += mask * (reflection * foil + vec3(0.023 + 0.046 * backside) + 0.12 * backside * light);
		result += backside * (0.09 + 0.11 * foil) * silk;
		result *= 1.0 - shadow;
		result += foil * (0.22 * lobe(edge / 0.024) + 0.24 * valley * crease_light);
		result += mix(foil, vec3(1.0), 0.47) * (line + 0.73 * corner);
		result += 0.18 * foil * lobe((edge - 0.005) / px) + shine * gold;
	}

	// A bright edge and a soft opposing shadow describe a pressed groove.
	// The marks are attached to the print, including on the reverse side.
	if (crease_memory.x + crease_memory.y > 0.0) {
		vec2 folds = vec2(dot(source, imprints.xy), dot(extent * 0.25 - abs(source), imprints.zw));
		vec2 dist = folds * min(ratio.x, ratio.y) * hit.face;
		vec2 lift = (dist + px * 1.4) / (px * 1.8);
		vec2 dip = (dist - px * 2.8) / (px * 3.4);
		float bright = dot(crease_memory, 1.0 / (1.0 + lift * lift));
		float dark = dot(crease_memory, 1.0 / (1.0 + dip * dip));
		result *= 1.0 - mask * dark * (day ? 0.13 : 0.25);
		result += mask * bright * (day ? vec3(0.11) : 0.15 * light);
	}
	float along = dot(hit.point.xy, vec2(-crease.y, crease.x));
	float sparkle = lobe(9.0 * (along / length(block.xy) - 2.0 * progress + 1.0));
	result += sin(PI * progress) * sparkle * lobe(hinge / 0.006) * (day ? vec3(0.23) : 0.83 * gold);
	return mix(page, result, fold_amount);
}

void fragment() {
	bool tall = SCREEN_PIXEL_SIZE.x > SCREEN_PIXEL_SIZE.y;
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	vec2 screen = ((tall ? SCREEN_UV.yx : SCREEN_UV) - 0.5) * extent;
	vec2 p = (screen - camera.xy) / camera.z;
	vec3 light = paper_light(p);
	StackHit hit = trace_stack(p);
	vec3 color = vec3(0.0);
	if (fwidth(hit.t) > 0.02 || fwidth(hit.side) + fwidth(hit.face) > 0.5) {
		vec2 delta = vec2(0.125, 0.375) * px / camera.z;
		for (int i = 0; i < 4; i++) {
			StackHit sample_hit = trace_stack(p + delta);
			color += 0.25 * (sample_hit.side == 0.0 ? studio(p, light, FRAGCOORD.xy) : shade_stack(sample_hit, p + delta, light, px, tall));
			delta = vec2(-delta.y, delta.x);
		}
	} else {
		color = hit.side == 0.0 ? studio(p, light, FRAGCOORD.xy) : shade_stack(hit, p, light, px, tall);
	}
	COLOR = vec4(color, 1.0);
}
