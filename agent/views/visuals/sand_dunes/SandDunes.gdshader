shader_type canvas_item;
render_mode unshaded, blend_mix;

#include "res://agent/views/visuals/sand_dunes/DuneField.gdshaderinc"

#include "res://agent/views/visuals/sand_dunes/DuneLens.gdshaderinc"
const float PIXEL_COVERAGE = 0.80;
const float DRIFT_SPEED = 0.67;
const float HOP_SPEED = 0.53;
const vec2 ECLIPSE_CENTER = vec2(0.708, 0.214);

uniform sampler2D underlay : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D starfall : repeat_disable, filter_linear;
uniform sampler2D whale_map : repeat_disable, filter_linear;
uniform float phase = 0.0;
uniform float tide = 0.0;
uniform bool light_theme = false;
uniform vec2 pointer = vec2(0.0);
uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float elapsed = 0.0;
uniform float gust = 0.0;
uniform float wind_time = 0.0;
uniform float wind_speed = 1.0;
uniform float gust_history[16];
uniform vec2 gust_grid = vec2(4.0, 0.0);
uniform float meteor = 1.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.76;

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

float dust(vec2 p) {
	return 0.55 * noise2(p) + 0.28 * noise2(p * 2.13 + 17.3) + 0.17 * noise2(p * 4.32);
}

float bell(float x) {
	return exp(-x * x);
}

// One grain per cell. Leave enough space for its soft edge before the cell boundary.
float grains(vec2 p, float radius, float t, float shutter) {
	vec2 cell = floor(p);
	float seed = hash(cell);
	float inset = shutter > 0.0 ? 0.29 : 0.22;
	vec2 offset = fract(p) - inset - (1.0 - 2.0 * inset) * vec2(seed, hash(cell + 7.0));
	float blink = 0.5 + 0.5 * sin(t * (1.4 + seed) + 135.0 * seed);
	// The local x axis follows the grain path. Approximate the exposure
	// with a widened Gaussian of equal integral to avoid strobing in gusts.
	float r = min(0.14, radius);
	float along = min(0.17, sqrt(r * r + shutter * shutter / 6.0));
	vec2 uv = offset / vec2(along, r);
	return smoothstep(0.74, 0.98, seed) * blink * exp(-dot(uv, uv)) * r / along;
}

#include "res://agent/views/visuals/sand_dunes/StarTide.gdshaderinc"
#include "res://agent/views/visuals/sand_dunes/Eclipse.gdshaderinc"

// Reduce coverage on type and its immediate surroundings without mipmaps.
float background_mask(vec2 uv, vec2 pixel) {
	vec3 base = textureLod(underlay, uv, 0.0).rgb;
	vec2 d = pixel * 1.28;
	vec3 local = 0.25 * (textureLod(underlay, uv + d, 0.0).rgb + textureLod(underlay, uv - d, 0.0).rgb +
	                     textureLod(underlay, uv + vec2(d.x, -d.y), 0.0).rgb +
	                     textureLod(underlay, uv + vec2(-d.x, d.y), 0.0).rgb);
	vec3 luma = vec3(0.2126, 0.7152, 0.0722);
	float ink = dot(base, luma);
	vec3 sides =
	    textureLod(underlay, uv + vec2(d.x, 0.0), 0.0).rgb + textureLod(underlay, uv - vec2(d.x, 0.0), 0.0).rgb +
	    textureLod(underlay, uv + vec2(0.0, d.y), 0.0).rgb + textureLod(underlay, uv - vec2(0.0, d.y), 0.0).rgb;
	float near_ink = dot(0.44 * local + 0.14 * sides, luma);
	if (light_theme) {
		ink = 1.0 - ink;
		near_ink = 1.0 - near_ink;
	}
	float stroke = smoothstep(0.16, 0.64, ink);
	// Preserve thin strokes when the solar bead or a bright wave
	// passes under a line of text.
	float halo = smoothstep(0.122, 0.358, near_ink);
	return (light_theme ? 0.81 : 1.0) * (1.0 - 0.99 * stroke) * (1.0 - 0.84 * halo);
}

uniform sampler2D lighting : repeat_disable, filter_linear;
uniform sampler2D terrain : repeat_disable, filter_linear;

float height_at(vec2 p) {
	vec3 field = textureLod(terrain, field_uv(p), 0.0).rgb;
	float height = unpack_height(field.rg);
	// Bilinear filtering rounds a sharp summit by a different amount in
	// each row. Reconstruct its narrow tip where the lip mask is nonzero.
	if (field.b > 0.14 && p.y < 8.0 && p.y > 2.0) {
		float side = p.x - crest_x(p.y);
		float tip = crest_height(p.y) - abs(side) * (side < 0.0 ? 0.86 : 0.70);
		height = mix(height, max(height, tip), smoothstep(0.14, 0.51, field.b));
	}
	return height;
}

#include "res://agent/views/visuals/sand_dunes/Traveler.gdshaderinc"
#include "res://agent/views/visuals/sand_dunes/SandMaterial.gdshaderinc"

// Integrate low dust along the viewing ray. The same ridges that cast
// shadows on the bed also occlude the suspended grains in the valley.
vec3 air_light(vec3 color, vec3 eye, vec3 ray, float z, float t) {
	float span = min(17.0, z - 3.6);
	if (span <= 0.0) {
		return color;
	}
	float forward = bell((ray.x - 0.365) * 3.28);
	float fog = 1.0 - exp(-0.064 * span);
	vec3 air = vec3(0.331, 0.209, 0.265) + vec3(0.50, 0.282, 0.072) * forward;
	air = mix(air, vec3(0.062, 0.172, 0.306) + vec3(0.388, 0.158, 0.043) * forward, tide);
	vec3 result = mix(color, air, fog);
	float total = 0.0;
	float step_length = span / 14.0;
	for (int i = 0; i < 14; i++) {
		float d = 3.6 + step_length * (float(i) + 0.5);
		vec3 p = eye + d * ray;
		vec2 uv = field_uv(p.xz);
		float height = unpack_height(textureLod(terrain, uv, 0.0).rg);
		float ceiling = max(0.0, 0.5 - textureLod(lighting, uv, 0.0).b) * SHADOW_RANGE;
		float h = max(0.0, p.y - height);
		float sun = smoothstep(-0.055, 0.14, h - ceiling);
		float stream = noise2(vec2((p.x - 0.47 * p.z) * 1.19 + 0.087 * t, p.z * 0.47));
		total += (0.09 + 0.91 * sun) * exp(-1.4 * h) * (0.37 + 1.26 * stream);
	}
	float shaft = 1.0 - exp(-0.113 * total * step_length);
	result += mix(vec3(0.54, 0.23, 0.082), vec3(0.047, 0.211, 0.307), tide) * shaft * (0.86 + 1.51 * forward);
	result += mix(vec3(0.52, 0.348, 0.161), vec3(0.614, 0.339, 0.14), tide) * bell((ray.x - 0.313) * 6.7) *
	          smoothstep(7.6, 11.7, z);
	return result;
}

vec3 sand_surface(vec3 origin, vec3 ray, vec3 sky, float t, float px, float z) {
	vec3 p = origin + z * ray;
	vec4 lightmap = textureLod(lighting, field_uv(p.xz), 0.0);
	float lip = textureLod(terrain, field_uv(p.xz), 0.0).b;
	vec2 slope = lightmap.rg * 2.0 - 1.0;
	vec3 normal = vec3(slope.x, sqrt(max(0.0, 1.0 - dot(slope, slope))), slope.y);
	lightmap.b = max(0.0, 2.0 * lightmap.b - 1.0);
	vec3 col = sand_light(p, normal, lightmap.ba, lip, ray, z, px, wind_time);

	col = air_light(col, origin, ray, z, t);
	col = mix(col, sky, max(smoothstep(18.0, 27.0, z), smoothstep(15.0, 18.5, abs(p.x))));
	if (ray.x > 0.0 && ray.x < 0.55) {
		col = footprints(col, p.xz, TRAVELER_FOOT, px * z);
		float trail = segment(p.xz, TRAVELER_FOOT, vec2(1.19, 7.14));
		col *= 1.0 - 0.32 * bell(trail * 12.0) * bell((p.z - 7.91) * 2.8);
		col = pilgrim(col, origin, ray, TRAVELER_FOOT, TRAVELER_SIZE, z, wind_time);
	}
	return col;
}

#include "res://agent/views/visuals/sand_dunes/SandDrift.gdshaderinc"

vec3 landscape(vec3 origin, vec3 ray, vec3 sky, float t, float px, out float depth) {
	// Keep the first visible depth for the wind pass.
	float z = 0.65;
	float last = z;
	const float HIT_SLOPE = 0.00024;
	float gap = 0.0;

	for (int i = 0; i < 224; i++) {
		vec3 p = origin + z * ray;
		gap = p.y - height_at(p.xz);
		if (gap <= HIT_SLOPE * z || p.z > 28.0 || abs(p.x) > 18.5) {
			break;
		}
		last = z;
		// Resolve narrow crests even when a ray only grazes the surface.
		// Relax the minimum step only for long tangents that would stall the march.
		float step_size = max(i < 144 ? 0.012 : 0.085, gap * 0.49);

		z += step_size;
	}
	vec3 col = sky;
	if (gap <= HIT_SLOPE * z) {
		for (int i = 0; i < 6; i++) {
			float mid = (last + z) * 0.5;
			vec3 hit = origin + ray * mid;
			if (hit.y > height_at(hit.xz) + HIT_SLOPE * mid) {
				last = mid;
			} else {
				z = mid;
			}
		}
		col = sand_surface(origin, ray, sky, t, px, z);
	}
	depth = z;
	return col;
}

void fragment() {
	float aspect = render_size.x / render_size.y;
	float px = PIXEL_COVERAGE * fwidth(UV.y);
	float t = elapsed;
	vec2 view = (UV - 0.5) * framing_size(aspect);
	vec3 origin = eye_position(pointer, t);
	vec3 ray = vec3(view.x * LENS + 0.036, -0.104 - view.y * LENS, 1.0);
	vec3 sky = vec3(0.0);
	if (UV.y < 0.56) {
		sky = sunset(UV, aspect, px, t);
	}
	vec2 pixel = fwidth(view) * LENS;
	px = max(px, max(pixel.x, pixel.y) * PIXEL_COVERAGE / LENS);
	vec3 col = sky;
	float depth = 30.0;
	if (ray.y < 0.0) {
		col = landscape(origin, ray, sky, t, px, depth);
	}
	// Only resample silhouettes. The sky already uses analytic pixel coverage.
	float contrast = fwidth(dot(col, vec3(0.30, 0.55, 0.15)));
	if (ray.y < 0.0 && contrast > 0.09) {
		vec2 offset = vec2(0.19, 0.42);
		vec3 sum = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			float edge_depth;
			sum += landscape(origin, ray + vec3(offset * pixel, 0.0), sky, t, px, edge_depth);
			offset = vec2(offset.y, -offset.x);
		}
		col = mix(col, sum * 0.25, 0.87 * smoothstep(0.09, 0.24, contrast));
	}
	// The low sun grazes broken cloud. A little forward scattering in
	// the distant air reveals the gaps without washing out the near lip.
	if (UV.y > 0.27 && UV.y < 0.565 && depth > 6.7) {
		vec2 delta = (UV - ECLIPSE_CENTER) * vec2(aspect, 1.0);
		float u = delta.x / delta.y;
		float zenith = bell((UV.y - 0.38) * 12.0) * smoothstep(0.27, 0.315, UV.y);
		float scatter = zenith * bell((u + 0.41) * 0.84) * smoothstep(6.7, 12.6, depth);
		float rays = dust(vec2(u * 5.25 + t * 0.051, 3.64));
		col += vec3(0.18, 0.123, 0.062) * scatter * (smoothstep(0.34, 0.77, rays) - 0.32);
	}
	if (phase > -2.0 && phase < 25.0 && UV.y < STARFALL_HEIGHT && depth > 5.9) {
		vec3 sparks = textureLod(starfall, UV / vec2(1.0, STARFALL_HEIGHT), 0.0).rgb;
		col += sparks * smoothstep(5.9, 7.4, depth);
	}
	col = blowing_sand(col, origin, ray, depth, px, wind_time);
	col *= 1.0 - 0.56 * dot(UV - 0.5, UV - 0.5);
	// Ease the intensities around the solar disc into a warm white.
	float peak = max(col.r, max(col.g, col.b));
	float highlight = smoothstep(0.86, 1.53, peak);
	col = mix(col, vec3(1.0, 0.89, 0.71), 0.23 * highlight);
	if (light_theme) {
		col = vec3(0.037, 0.027, 0.079) + col * vec3(1.02, 0.967, 0.903);
	} else {
		col = mix(col, col * col * (3.0 - 2.0 * clamp(col, vec3(0.0), vec3(1.0))), 0.13);
	}
	col += (hash(FRAGCOORD.xy) - 0.5) * 0.03;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), min(1.0, overlay_opacity * (1.0 + 0.22 * highlight)) * COLOR.a *
	                                                   background_mask(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
