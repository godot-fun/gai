shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"

uniform vec2 panel_size;
uniform vec3 glass : source_color;
uniform vec2 contacts[8];
varying vec2 port;
varying vec2 pixel;
varying vec4 params;
varying vec4 ink;
varying float bank;

void vertex() {
	pixel = VERTEX + panel_size * 0.5;
	ink = COLOR;
	params = INSTANCE_CUSTOM;
	port = contacts[INSTANCE_ID];
	bank = float(INSTANCE_ID % 2);
}

void fragment() {
	float age = params.x;
	float live = step(0.0, params.y);
	// Negative values encode the reverse transition for a returned tool.
	float progress = params.y < 0.0 ? -params.y - 1.0 : params.y;
	float echo = params.z;
	float icon = params.w;
	vec3 tint = ink.rgb;
	vec2 uv = pixel / panel_size;
	float w = panel_size.x;
	float h = panel_size.y;
	float stroke = clamp(h / 90.0, 1.0, 2.12);
	float cut = min(h * 0.22, w * 0.074);
	vec2 p = vec2(mix(pixel.x, w - pixel.x, bank), pixel.y);
	vec2 q = panel_size - p;
	float bevel = (min(p.x + p.y, q.x + q.y) - cut) * 0.707107;
	float edge = min(bevel, min(min(p.x, p.y), min(q.x, q.y)));
	float mask = smoothstep(-0.65, 0.65, edge);
	float u = p.x / w;
	float depth = 0.23 + 0.66 * live + 0.38 * echo;
	float left = bell(pixel.x / (0.41 * w));
	float slant = uv.x + 0.39 * uv.y * h / w;
	float glint = bell((slant - fract(age * 0.34) * 1.8 + 0.28) * 8.0);
	float dots = bell(length(fract(pixel / 4.0) - 0.5) * 5.6);
	float chamfer = hair(bevel, 1.6 * stroke);
	float cap = 1.0 - smoothstep(0.0, 0.24, min(u, 1.0 - u));
	float sheen = 0.03 * glint * live + 0.038 * (1.0 - uv.y);
	vec3 face = mix(glass, tint, 0.025 + sheen + (0.04 + 0.058 * live + 0.06 * echo) * left);
	face = mix(face, tint, dots * cap * (0.055 + 0.083 * live));
	float emboss = (0.038 + 0.09 * live) * bell(edge / 5.5);
	float outer = max(chamfer, hair(p.x, 1.75 * stroke) * (1.0 - smoothstep(0.23, 0.71, uv.y)));
	float accent = max(outer, hair(q.x, 1.75 * stroke) * smoothstep(0.64, 0.88, uv.y));
	float lip = 0.20 + 0.37 * live + 0.23 * echo;
	face = mix(face, tint, lip * hair(edge - 0.65 * stroke, 1.15 * stroke) + 0.08 * hair(edge - 3.5, 0.80) + emboss);
	float emission = 0.0;
	if (icon > 0.0) {
		vec2 box = abs(pixel - vec2(icon, h * 0.5));
		float hex = max(box.y, dot(box, vec2(0.8660254, 0.5))) - icon * 0.655;
		float inside = 1.0 - smoothstep(-1.0, 0.0, hex);
		face = mix(face, tint, inside * (0.064 + 0.052 * live));
		face = mix(face, tint, hair(hex, 0.90 * stroke) * (0.29 + 0.32 * live));
		emission += bell(hex / 3.0) * live * 0.13 + 0.35 * hair(hex, 1.78 * stroke) * smoothstep(icon * 0.53, icon * 0.68, box.x);
	}
	vec2 diff = pixel - port;
	vec2 size = abs(port.x - w * 0.5) > 0.1 ? vec2(3.7, 0.126 * h) : vec2(0.126 * h, 3.7);
	vec2 contact = diff / size;
	float supply = exp2(-dot(contact, contact));
	float aperture = length(diff) / length(max(port, panel_size - port));
	float wave = 1.28 * progress - 0.08 - aperture;
	float opening = smoothstep(-0.18, 0.03, wave);
	emission += mask * (0.49 * bell(wave * 18.0) + 0.84 * bell(wave * 94.0));
	float rail = (0.5 + 0.5 * sin(14.0 * u - 4.9 * age));
	float pilot = bell((u - 0.16 - 0.68 * fract(age * 0.81)) * 14.0);
	float bracket = step(0.32, u) * step(u, 0.59);
	float marks = abs(fract((p.x - 0.45 * p.y) / 6.0) - 0.5);
	float slots = bracket * (1.0 - smoothstep(0.12, 0.24, marks));
	emission += slots * hair(p.y - 1.65 * stroke, 2.4 * stroke) * (0.14 + 0.39 * live * rail);
	emission += live * pilot * (1.3 * hair(q.y - 1.25 * stroke, 1.7 * stroke) + 0.18 * bell(q.y / 6.0));
	emission += supply * (0.22 + depth * 0.55);
	float glow = bell(edge / 6.0) * (0.093 * cap + 0.032) * depth;
	float base = mask * 0.993;
	float hit = accent * 0.91 * smoothstep(-1.15, -0.5, edge);
	vec3 paint = mix(face, tint, hit) * base;
	float halo = clamp(glow + emission + hit * (1.0 - mask), 0.0, 1.0);
	halo *= light_theme ? 0.64 : 1.0;
	paint += (tint - paint * (light_theme ? 1.0 : 0.36)) * halo;
	COLOR = vec4(paint, base + (1.0 - base) * halo) * ink.a * opening;
}
