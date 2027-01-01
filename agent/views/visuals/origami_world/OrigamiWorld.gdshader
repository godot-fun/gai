shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/origami_world/PaperLight.gdshaderinc"

uniform vec4 layout_data;
uniform vec4 profile;
uniform vec2 perimeter[16];

struct Hit {
	vec2 source;
	vec2 signs;
	vec2 height;
	float depth;
};

// Intersect the ray (q + slope * z, z) with the pleats in unfolded
// coordinates. Only test columns that cross the entire depth interval.
Hit trace_sheet(vec2 p) {
	float aspect = layout_data.x, pitch = layout_data.y, skew = layout_data.z, stride = layout_data.w;
	float a = profile.x, b = profile.y, c = profile.z, d = profile.w;
	mat3 inverse_view = transpose(orientation);
	vec3 eye = inverse_view * vec3(0.0, 0.0, camera.w);
	vec3 ray = inverse_view * vec3(p, -camera.w);
	vec2 slope = ray.xy / min(ray.z, -0.0001);
	vec2 q = eye.xy - slope * eye.z;
	Hit hit = Hit(vec2(0.0), vec2(0.0), vec2(0.0), -2.0);
	float span = stride * 0.5 * d;
	float du = slope.x / a;
	for (int i = 0; i < 4; i++) {
		float mid = (float(i) - 1.5) * pitch;
		float u = q.x / a - mid;
		if (abs(u) > pitch * 0.5 + abs(du) * span + 0.00001) { continue; }
		float su = 1.0 - 2.0 * mod(float(i), 2.0);
		float v = (q.y - b * su * u) / c;
		float dv = (slope.y - b * su * du) / c;
		for (int j = 0; j < 4; j++) {
			float row = (float(j) - 1.5) * stride;
			float sv = 1.0 - 2.0 * mod(float(j), 2.0);
			float denom = 1.0 - d * sv * dv;
			if (abs(denom) < 0.000001) { continue; }
			float z = d * sv * (v - row) / denom;
			if (z <= hit.depth || abs(z) > span + 0.00001) { continue; }
			vec2 local = vec2(u + du * z, v - row + dv * z);
			vec2 source = vec2(mid + local.x, row + local.y + skew * su * local.x);
			if (abs(local.x) <= 0.5 * pitch + 0.000001 && abs(local.y) <= 0.5 * stride + 0.000001 &&
					abs(source.x) <= aspect * 0.5 && abs(source.y) <= 0.5) {
				hit = Hit(source, vec2(su, sv), vec2(-sv * su * local.x, sv * local.y), z);
			}
		}
	}
	return hit;
}

vec3 studio(vec2 p, vec3 light, vec2 frag) {
	float aspect = layout_data.x, pitch = layout_data.y, skew = layout_data.z;
	// Project the zigzag silhouette onto a diffuse surface below the paper.
	vec3 axis = vec3(p - vec2(0.026, 0.117), -camera.w);
	vec3 ray = transpose(orientation) * axis;
	vec3 eye = transpose(orientation) * vec3(0.0, 0.0, camera.w);
	vec2 q = eye.xy - ray.xy * eye.z / min(ray.z, -0.0001);
	float u = sqrt(q.x * q.x + 0.007) / profile.x - pitch;
	float wave = pitch * 0.5 - sqrt(u * u + 0.006);
	q.y -= (profile.y - profile.z * skew) * wave * 0.88;
	vec2 dist = abs(q) - 0.5 * profile.xz * vec2(aspect, 1.0);
	float blur = length(max(dist, vec2(0.0)));
	// Bounce light just outside the actual cut edges. Measure in the
	// projected plane, where the paper can overlap its own silhouette.
	float nearest = 2.0;
	vec2 start = perimeter[15];
	for (int i = 0; i < 16; i++) {
		vec2 segment = perimeter[i] - start;
		vec2 rel = p - start;
		float t = clamp(dot(rel, segment) / max(0.000001, dot(segment, segment)), 0.0, 1.0);
		vec2 delta = rel - t * segment;
		nearest = min(nearest, dot(delta, delta));
		start = perimeter[i];
	}
	float edge = sqrt(nearest) * camera.z;
	return studio_light(p, aspect, light, blur, edge, frag);
}

vec3 shade_paper(Hit hit, vec2 p, vec3 light, float px, bool tall) {
	float aspect = layout_data.x, pitch = layout_data.y, skew = layout_data.z, stride = layout_data.w;
	float a = profile.x, b = profile.y, c = profile.z, d = profile.w;
	float amount = fold_amount;
	float phase = fold_phase;
	vec2 signs = hit.signs;
	vec2 extent = vec2(aspect, 1.0);
	vec2 uv = hit.source / extent + 0.5;
	if (tall) { uv = uv.yx; }
	vec3 n = orientation * vec3(signs.x * signs.y * d * b, -signs.y * d * a, c * a);
	float facing = dot(n, -normalize(vec3(p, -camera.w)));
	vec4 ink = protected_ui(uv);
	float mask = 1.0 - 0.48 * ink.a;
	float lod = clamp(-log2(max(0.02, abs(facing))) * 0.55, 0.0, 2.25);
	vec3 page = mix(ink.rgb, textureLod(ui, uv, lod).rgb, 0.83 * amount);
	vec3 key = normalize(vec3(-0.48 + 0.24 * sin(phase), -0.76, 0.56));
	float sun = dot(n, key);
	vec2 crest = 0.5 * vec2(pitch, stride) - hit.height;
	vec2 valley = 0.5 * vec2(pitch, stride) + hit.height;
	float shade = exp2(-valley.y * 13.0) * 0.66 + exp2(-valley.x * 16.0) * 0.57;
	float grazing = 1.0 - min(abs(facing), 1.0);
	float spec = lobe(4.0 * (n.x + p.x * 0.38 - 0.46 * sin(phase)));
	float sweep = p.x - 0.83 * sin(phase + p.y * 1.5);
	float gild = lobe(12.0 * sweep);
	vec3 gold = vec3(1.0, 0.65, 0.26);
	vec3 reflection = mix(light, gold, gild);

	// Use the projected tangents to keep the bright edge a pixel wide,
	// even when a fold turns almost edge-on to the camera.
	vec3 ex = orientation * vec3(a, signs.x * b, 0.0);
	vec3 ey = orientation * vec3(0.0, c, signs.y * d);
	vec2 dx = ex.xy + p * (ex.z / camera.w);
	vec2 dy = ey.xy + p * (ey.z / camera.w);
	float det = abs(dx.x * dy.y - dx.y * dy.x);
	vec3 ratio = det * camera.z / max(vec3(0.001), vec3(length(dy), length(dx), length(dx - skew * signs.x * dy)));
	ratio = max(ratio, vec3(0.135));
	vec2 rim = (0.5 * extent - abs(hit.source)) * ratio.xz;
	float edge = min(rim.x, rim.y);
	float ridge = min(crest.x * ratio.x, crest.y * ratio.y);
	float groove = min(valley.x * ratio.x, valley.y * ratio.y);
	float crease = min(ridge, groove);
	float glow = 0.46 * lobe(crease / (px * 1.15)) + 0.23 * lobe(crease / 0.005);
	float rim_light = 0.64 * lobe(edge / (px * 1.45)) + 0.18 * lobe(edge / 0.005);
	float glint = lobe(sweep * 56.0) * lobe(min(crease, edge) / 0.004);
	float sparkle = lobe(min(ridge, edge) / 0.006) * lobe(max(min(crest.x, valley.x), min(crest.y, valley.y)) / 0.016);
	float highlight = pow(0.5 + 0.5 * sin(phase * 2.0 + hit.source.x * 5.0 - hit.source.y * 8.0), 5.0);
	if (facing <= 0.0) { page = vec3(0.21, 0.22, 0.29) + light * 0.28; }
	if (day) {
		page *= mix(vec3(1.0), reflection, 0.23 * amount);
		page *= 1.0 - amount * (0.14 - 0.16 * sun + min(0.47, shade * 0.44));
		page = mix(page, reflection * 0.28, amount * glow * 0.54);
		page += amount * ((0.18 * lobe(ridge / 0.016) + 0.52 * rim_light + 0.48 * glint * gold) * mask);
		page += amount * (0.24 * sparkle * highlight + vec3(0.06, 0.048, 0.03) * spec);
	} else {
		page *= 1.0 - amount * (0.05 - sun * 0.25);
		page += amount * (0.009 + 0.074 * max(sun, 0.0)) * mask;
		page += mask * amount * reflection * (0.070 + 0.06 * sun + spec * 0.125 + 0.16 * exp2(-ridge * 12.0) + 0.08 * grazing * grazing);
		page *= 1.0 - amount * min(0.86, shade);
		page += amount * reflection * (0.18 * lobe(ridge / 0.024) + 0.21 * lobe(edge / 0.018));
		page += amount * mix(reflection, vec3(1.0), 0.52) * (glow * (0.36 + 0.64 * lobe(ridge / 0.017)) + rim_light);
		page += amount * gold * glint * (0.45 + 0.47 * charge);
		page += amount * (sparkle * (0.19 + 0.72 * highlight) + 0.18 * reflection * lobe((edge - 0.004) / px));
	}
	return page;
}

void fragment() {
	bool tall = SCREEN_PIXEL_SIZE.x > SCREEN_PIXEL_SIZE.y;
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	vec2 screen = ((tall ? SCREEN_UV.yx : SCREEN_UV) - 0.5) * vec2(layout_data.x, 1.0);
	vec2 p = (screen - camera.xy) / camera.z;
	vec3 light = paper_light(p);
	Hit hit = trace_sheet(p);
	vec3 color = vec3(0.0);
	float jump = fwidth(hit.depth);
	if (jump > 0.025 || length(fwidth(hit.signs)) > 0.5) {
		vec2 delta = vec2(0.125, 0.375) * px / camera.z;
		for (int i = 0; i < 4; i++) {
			Hit sample_hit = trace_sheet(p + delta);
			color += 0.25 * (sample_hit.depth < -1.0 ? studio(p, light, FRAGCOORD.xy) : shade_paper(sample_hit, p + delta, light, px, tall));
			delta = vec2(-delta.y, delta.x);
		}
	} else {
		color = hit.depth < -1.0 ? studio(p, light, FRAGCOORD.xy) : shade_paper(hit, p, light, px, tall);
	}
	COLOR = vec4(color, 1.0);
}
