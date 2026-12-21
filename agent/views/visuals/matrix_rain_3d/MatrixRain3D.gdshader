shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://agent/views/visuals/matrix_rain_3d/MatrixOptics.gdshaderinc"

uniform float eye_height = 6.8;
uniform float upper_span = 0.8;

varying flat float seed;
varying flat float depth;
varying flat float fall;
varying flat float period;
varying flat float tool;
varying flat float water;
varying flat float crest;
varying vec2 local;

void vertex() {
	seed = fract(float(INSTANCE_ID + 1) * 0.75487767);
	fall = INSTANCE_CUSTOM.x;
	depth = INSTANCE_CUSTOM.y;
	tool = INSTANCE_CUSTOM.z;
	float bearing = INSTANCE_CUSTOM.w;
	period = (seed < 0.28 || tool > 0.0) ? 30.0 : (seed < 0.72 ? 40.0 : 60.0);
	water = step(1.5, UV.y);
	float age = mod(fall, period);
	crest = age / (tool > 0.0 ? 26.0 : 18.0);
	if (water > 0.0) {
		// A world-space circle projects to a sheared ellipse. Cover its near
		// edge here and undo the foreshortening per fragment below.
		float reach = 1.55 + (tool > 0.0 ? 6.5 : 2.1 + seed * 2.4) * 0.9 * sqrt(crest);
		if (crest >= 1.0 || (depth > 65.0 && seed < 0.62)) {
			reach = 0.0;
		}
		local = (UV - vec2(0.5, 2.5)) * (2.0 * reach * depth / max(1.0, depth - reach));
		VERTEX = vec2(local.x - local.y * bearing, -local.y * eye_height / max(1.0, depth));
	} else {
		local = vec2((UV.x - 0.5) * 2.6, mix(-eye_height - upper_span * depth, 22.0, UV.y));
		VERTEX = local;
	}
}

// Ring, delayed echo and a short, grazing flash at the point of contact.
vec3 impact(vec3 tint) {
	vec2 p = local * depth / max(depth - local.y, 1.0);
	float radius = length(p);
	float spread = (tool > 0.0 ? 6.5 : 2.1 + seed * 2.4) * (0.9 * sqrt(crest));
	float edge = max(fwidth(radius), 0.012);
	float arc = 0.67 + 0.33 * sin(p.x * 4.0 + p.y * 3.0 + seed * 50.0 + elapsed * 3.5);
	float ring = 1.0 - smoothstep(0.0, edge + 0.028, abs(radius - spread));
	float echo = 1.0 - smoothstep(0.0, edge + 0.024, abs(radius - spread * 0.74));
	float glint = exp2(-dot(p * vec2(0.58, 1.6), p) * 4.0 - crest * 12.0);
	float energy = (1.0 - smoothstep(0.06, 0.94, crest)) * (tool > 0.0 ? 1.8 : 1.16);
	float wash = exp2(-abs(radius - spread) * 4.1) * 0.22;
	vec3 rim = mix(tint, vec3(0.7, 1.0, 0.93), (1.0 - light_mode) * arc * 0.55);
	return ((ring * rim + (wash + echo * 0.39) * tint) * arc + glint * tint) * energy;
}

// A small fan of droplets launched by the same impact clock as the wake.
// Staggered flight times keep the spray attached to the surface on landing.
float spray(float x, float height, float pixel) {
	if (height > 1.9 || crest >= 0.47 || depth > 49.0) {
		return 0.0;
	}
	float energy = 0.0;
	for (int i = 0; i < 6; ++i) {
		float id = float(i);
		float rand = fract(seed * 7.5 + id * 0.381966);
		float t = crest * (2.55 + rand * 2.0);
		float lift = (0.48 + rand * 0.83) * (tool > 0.0 ? 1.4 : 1.0);
		float side = (mod(id, 2.0) * 2.0 - 1.0) * (0.54 + 0.67 * fract(rand * 4.0));
		vec2 offset = vec2(x, height) - vec2(side * t, 4.0 * lift * t * (1.0 - t));
		offset.y *= 0.64 + 0.3 * sin(PI * t);
		float radius = max(pixel * 0.77, 0.026 + rand * 0.021);
		energy += exp2(-dot(offset, offset) / (radius * radius)) * (1.0 - smoothstep(0.7, 1.0, t));
	}
	return energy * smoothstep(0.0, 0.03, crest);
}

// At the surface the reflection still matches the exact glyph overhead.
// Small ripples break it into horizontal strokes with increasing distance.
vec3 stream(vec3 tint) {
	float mirror = step(0.0, local.y);
	float h = abs(local.y);
	float x = local.x;
	float shimmer = 1.0;
	float pixel = fwidth(local.y);
	if (mirror > 0.0) {
		float ripple = sin(h * 5.2 + elapsed * 2.1 + seed * 6.0) + 0.5 * sin(h * 14.2 - elapsed * 3.3);
		float grain = hash21(vec2(floor(h * 9.0), seed * 451.0));
		float distortion = smoothstep(0.0, 6.0, h);
		x += (0.23 * ripple + 0.45 * (grain - 0.5)) * distortion;
		h += (ripple * 0.35 + (grain - 0.5) * 0.9) * distortion;
		shimmer = (0.32 + grain * 0.66) * exp2(-h * 0.14) * (1.0 - smoothstep(16.0, 22.0, h));
	}
	// The head flows through fixed cells. Only a small, staggered subset of
	// characters changes at any one time, including when reasoning speeds up.
	float row = floor(h);
	float age = mod(row + 0.5 + fall + 1.0, period) - 1.0;
	float trail = period * (0.48 + 0.40 * fract(seed * 7.13));
	float wake = max(age, 0.0);
	float head = 1.0 - smoothstep(0.0, 1.08, abs(age));
	float tail = (1.0 - smoothstep(0.0, trail, wake)) * smoothstep(-1.0, -0.18, age);
	vec2 key = vec2(seed * 183.0, row);
	float noise = hash21(key);
	float tick = floor(elapsed * (0.42 + 2.4 * noise) + seed * 9.0);
	float index = floor(hash21(key + vec2(mod(tick, 256.0) * 0.037, 0.0)) * atlas_grid * atlas_grid);
	vec2 tile = vec2(mod(index, atlas_grid), floor(index / atlas_grid));
	vec2 cell = vec2(x * 0.94, 0.5 - fract(h));
	vec2 uv = (tile + 0.5 + clamp(cell, vec2(-0.43), vec2(0.43))) / atlas_grid;
	float focus = (1.0 - smoothstep(8.0, 18.0, depth)) * 3.9;
	float lod = max(log2(cell_pixels * max(pixel, 0.001)), focus) + mirror * 0.75;
	float glyph = textureLod(glyph_atlas, uv, clamp(lod, 0.0, 3.8)).a;
	float mask = 1.0 - smoothstep(0.36, 0.50, max(abs(cell.x), abs(cell.y)));
	float ink = smoothstep(0.025, 0.86, glyph) * mask;
	float bloom = textureLod(glyph_atlas, uv, clamp(lod + 1.9, 2.8, 4.0)).a * mask;
	float pulse = 0.5 + 0.5 * cos(h * 0.51 + fall * (TAU / (tool > 0.0 ? 15.0 : 20.0)) + seed * 40.0);
	float spark = pow(pulse, 9.0) * smoothstep(0.53, 0.94, noise);
	float fresh = exp2(-wake * 0.34);
	float rich = (0.65 + 0.63 * noise) * (0.57 + 0.45 * fresh) + spark * 0.58;
	float gain = (0.96 + 0.09 * reasoning + 0.22 * answer + 0.38 * step(0.5, tool)) * tail;
	vec3 core = mix(vec3(0.82, 1.0, 0.94), tint * 0.46, light_mode);
	vec3 body = mix(tint, core, head * 0.88 + 0.1 * spark);
	float glow = 1.0 - 0.94 * light_mode;
	float front = mod(h + fall + 2.5, period) - 2.5;
	float halo = exp2(-x * x * 3.8 - front * front * 0.76);
	float ray = exp2(-abs(x) * 38.0 - wake * 0.24) * tail * step(0.66, seed);
	float radiance = (ink + bloom * glow * 0.52) * (rich + head * 1.20);
	float light = (halo * 0.35 + exp2(-x * x * 7.0) * tail * (0.011 + 0.065 * fresh)) * glow;
	float mist = spray(x, h, pixel);
	vec3 color = body * radiance * gain + tint * (light + ray * (0.20 + 0.25 * reasoning));
	color += mix(tint, core, 0.53) * mist * (tool > 0.0 ? 1.5 : 0.83);
	return color * shimmer * (1.0 - smoothstep(1.02, 1.3, abs(local.x)));
}

void fragment() {
	vec3 rgb;
	if (water > 0.0) {
		rgb = impact(COLOR.rgb);
	} else {
		rgb = stream(COLOR.rgb);
	}
	float wave = exp2(-abs((1.0 - reply_pulse) * 127.0 + depth - 100.0) * 0.18) * step(0.001, reply_pulse);
	float enter = smoothstep(0.0, 0.48, elapsed - 0.32 * (1.0 - smoothstep(8.0, 90.0, depth)));
	float leave = exit_phase + depth * 0.003 + 0.11 * seed;
	float fade = enter * (1.0 - smoothstep(0.52, 1.08, leave));
	rgb += exp2(-abs(leave - 0.64) * 19.0) * rgb * 0.92;
	rgb += wave * rgb.g * vec3(0.46, 0.8, 1.0);
	COLOR = composite(rgb, COLOR.a * fade, SCREEN_UV, SCREEN_PIXEL_SIZE);
}
