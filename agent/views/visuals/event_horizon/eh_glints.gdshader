// Pieces of the live display peeling off a fault, turning edge on,
// and accelerating toward the rim. Dimensions are in stage pixels.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D page_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D world_tex : filter_linear, repeat_disable;
#include "res://agent/views/visuals/event_horizon/eh_fault.gdshaderinc"
uniform vec2 u_size;
uniform vec2 u_center;
uniform float u_shadow;
uniform float u_cover;

varying vec3 bary;
varying vec3 normal_eye;
varying vec4 sliver;
varying vec2 source;
varying vec2 here;

vec2 glass_axis(float angle) {
	return vec2(cos(angle), sin(angle));
}

float glass_wall(vec2 ray) {
	vec2 reach = (step(vec2(0.0), ray) - u_center) * u_size;
	vec2 length_to_wall = abs(reach) / max(abs(ray), vec2(0.0001));
	return min(length_to_wall.x, length_to_wall.y);
}

vec2 corner(float id, vec3 style) {
	if (id < 1.5) {
		return vec2(1.0, 0.07);
	} else if (id < 2.5) {
		return vec2(-0.13 - 0.88 * style.y, 0.14 + 0.24 * style.x);
	}
	return vec2(-0.6 - 0.37 * style.z, -0.07 - 0.41 * style.x);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float phase = u_glass.z;
	float unit = min(u_size.x, u_size.y);
	float id = mod(seed.x, SPOKES);
	// Invert the angular warp near the break. A narrow spray leaves the
	// fracture first, followed by a few wide plates closer to the eye.
	float heading = (id - spoke_offset()) * EH_TAU / SPOKES;
	float r = 0.79 * glass_wall(glass_axis(heading)) / unit;
	vec3 seam = spoke(id, r);
	float angle = (seam.x - spoke_offset()) * EH_TAU / SPOKES;
	angle -= spoke_twist(angle, r);
	float fan = seed.z - 0.5;
	angle += 0.14 * fan;
	vec2 ray = glass_axis(angle);
	float wall = glass_wall(ray);
	vec3 key = eh_hash33(vec3(seed.wy * 10.0, u_glass.w * 71.0));
	float wide = pow(key.b, 32.0);
	float birth = 0.404 + 0.052 * seam.z + 0.246 * seed.y + 0.029 * wide;
	float age = clamp((phase - birth) / (0.173 + 0.126 * key.x + 0.058 * wide), 0.0, 1.0);
	float lift = sin(EH_PI * pow(age, 0.72));
	float launch = wall * (0.72 + 0.209 * key.g);
	float start = launch + unit * lift * (0.24 * seed.w - 0.08);
	float shadow = u_shadow * u_size.y;
	float reach = mix(start, shadow * 0.67, age * age);
	float spin = (0.23 + 0.87 * seed.w) * age * age - fan * lift * 0.44;
	vec2 center = u_center * u_size + glass_axis(angle - spin) * reach;
	float gain = smoothstep(0.0, 0.087, age) * (1.0 - smoothstep(0.84, 1.0, age));
	gain *= smoothstep(0.76, 1.07, reach / max(1.0, shadow));
	gain *= smoothstep(0.0, 0.69, u_glass.y) * u_cover;
	float base = unit * (0.0024 + 0.037 * pow(key.b, 6.7) + 0.040 * wide);
	float size = base * (0.81 + lift * (0.81 + 0.44 * wide)) * (1.0 - 0.83 * age * age);
	float az = angle + lift * (seed.w * 4.2 - 2.1) - spin;
	float roll = seed.z * 0.83 + age * (5.7 + 8.5 * seed.y);
	float tilt = seed.y * 0.4 + 0.85 * sin(0.61 * roll + key.x) * lift;
	vec3 x = vec3(glass_axis(az) * cos(tilt), sin(tilt));
	vec3 y0 = vec3(glass_axis(az + 0.5 * EH_PI), 0.0);
	vec3 y = y0 * cos(roll) + cross(x, y0) * sin(roll);
	vec3 z = cross(x, y);
	z *= z.z < 0.0 ? -1.0 : 1.0;
	float code = abs(UV.x);
	vec2 q = corner(code, seed.yzw);
	vec3 body = x * q.x + y * q.y + z * (0.043 * sign(UV.x));
	float face = UV.y;
	normal_eye = z;
	if (face > 0.5) {
		vec2 edge = corner(mod(face, 3.0) + 1.0, seed.yzw) - corner(face, seed.yzw);
		normal_eye = normalize(x * edge.y - y * edge.x);
		if (normal_eye.z < 0.0) {
			gain = 0.0;
		}
	}
	bary = vec3(1.0) - step(vec3(0.5), abs(vec3(code) - vec3(1.0, 2.0, 3.0)));
	if (face > 0.5) {
		bary.xy = vec2(step(0.5, abs(code - face)), step(0.0, UV.x));
	}
	vec2 pos = center + size * body.xy / (1.0 - 0.26 * lift * body.z);
	here = pos / u_size;
	vec2 offset = q.x * ray + q.y * vec2(-ray.y, ray.x);
	source = u_center + (ray * launch + offset * base) / u_size;
	sliver = vec4(gain, size, face, key.r);
	VERTEX = gain > 0.001 ? pos : vec2(-2.0);
}

void fragment() {
	vec3 n = normalize(normal_eye);
	vec2 dist = here - u_center;
	vec2 toward = -normalize(dist * u_size + 0.0001);
	// Read the part of the page the chip came from. The glass reflects
	// a different part of the sky as its normal turns.
	vec2 px = max(fwidth(here), vec2(0.000001));
	vec2 sample_at = clamp(source, px, 1.0 - px);
	vec2 from = SCREEN_UV + (sample_at - here) * SCREEN_PIXEL_SIZE / px;
	vec3 page = textureLod(page_tex, from, 0.0).rgb;
	vec2 mirror = u_center + dist * (0.57 + 0.21 * n.z) + n.xy * 0.21;
	vec2 chroma = (0.004 + 0.011 * (1.0 - abs(n.z))) * n.xy;
	vec3 reflected;
	reflected.r = textureLod(world_tex, mirror + chroma, 0.0).r;
	reflected.g = textureLod(world_tex, mirror, 0.0).g;
	reflected.b = textureLod(world_tex, mirror - chroma, 0.0).b;
	vec3 sky = eh_to_srgb(eh_aces(reflected));
	float light = dot(n, normalize(vec3(toward, 0.62)));
	float spec = pow(max(light, 0.0), 26.0);
	float edge = pow(1.0 - min(1.0, abs(n.z)), 3.0);
	float hue = smoothstep(-0.54, 0.62, -toward.x - 0.4 * toward.y + 0.8 * (sliver.w - 0.5));
	vec3 tint = mix(vec3(0.28, 0.63, 1.0), vec3(1.0, 0.51, 0.19), hue);
	// Fade the subpixel edges of both the triangle and its cut walls.
	float side = step(0.5, sliver.z);
	vec3 inward = mix(bary, vec3(min(bary.xy, 1.0 - bary.xy), 1.0), side);
	vec3 inset = inward / max(fwidth(bary), vec3(0.001));
	float border = min(inset.x, min(inset.y, inset.z));
	float rim = exp(-1.9 * border);
	float coverage = smoothstep(-0.46, 0.96, border);
	float shine = 0.62 * abs(light) + 0.31 * sliver.w;
	float bevel = exp(-0.58 * border);
	vec3 col = page * (0.90 - 0.60 * edge) + sky * (0.57 + edge * 0.49);
	col += tint * (0.05 + 0.22 * edge + 0.17 * abs(light));
	col += (tint + 0.53) * (0.72 * spec + (0.96 * rim + 0.38 * side) * shine);
	col += (0.53 * sky + tint * 0.23) * bevel;
	// Roll off the reflected disk before it clips a whole face white.
	float peak = max(col.r, max(col.g, col.b));
	float excess = max(peak - 0.72, 0.0);
	col *= (peak - excess + 0.34 * excess / (0.34 + excess)) / max(peak, 0.0001);
	float alpha = sliver.x * clamp(0.61 + 0.28 * side + 0.36 * bevel + spec, 0.0, 1.0);
	COLOR = vec4(col, 1.0) * alpha * coverage * mix(0.41, 1.0, smoothstep(0.5, 2.9, sliver.y));
}
