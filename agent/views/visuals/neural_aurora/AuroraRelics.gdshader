shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraCraft.gdshaderinc"

const int PYRAMID = 1;
const int DUNE = 2;
const int PRISM = 3;
const int OBELISK = 4;

varying flat int kind;
varying flat vec2 aa;
varying flat float seed;
varying flat float depth;
varying vec2 p;

void vertex() {
	int id = INSTANCE_ID;
	float i = float(id);
	seed = hash21(vec2(i, voyage.z * 91.27));
	float r = hash21(vec2(i + 1.27, voyage.z * 11.43 + 0.073));
	vec2 size;
	vec2 base;
	float angle = 0.0;
	kind = 0;
	p = vec2(2.0 * UV.x - 1.0, 1.0 - UV.y);
	if (subject == DUNES) {
		if (id < 7) {
			kind = PYRAMID;
			depth = 0.39 + i * 0.067;
			float x = (i - 2.31) * 0.43 + 0.139 * seed;
			float h = 0.169 + 0.123 * seed;
			if (id == 5) {
				x = 0.267;
				h = 0.351;
			}
			if (id == 6) {
				x = -0.248;
				h = 0.49 + 0.044 * r;
				if (variant_id % 2 == 1) {
					x = 0.0;
					h *= 0.91;
				}
			}
			size = vec2(h * (2.19 + 0.33 * r), h);
			base = vec2(x, 0.019);
		} else if (id < 11) {
			kind = DUNE;
			depth = 0.83 + 0.093 * (i - 7.0);
			size = vec2(extent.x * 1.87 + 0.67, extent.y * 1.17);
			base = vec2(0.0, 0.91 * extent.y + (i - 7.0) * 0.068 * scale_y());
		} else {
			kind = OBELISK;
			float j = i - 11.0;
			float side = mod(j, 2.0) < 0.5 ? -1.0 : 1.0;
			float offset = floor(j * 0.5);
			depth = 0.876 + 0.047 * offset;
			float h = 0.106 + 0.132 * offset;
			base = vec2(side * (0.231 + 0.146 * offset), 0.016 + 0.041 * offset);
			size = vec2(h * 0.33, h);
			if (variant_id == 2 || variant_id == 4) { size = vec2(0.0); }
		}
	} else {
		kind = PRISM;
		depth = 0.31 + 0.018 * i;
		float x = (seed - 0.5) * 2.31;
		float h = (0.094 + 0.39 * r * r) * (0.67 + 0.41 * abs(x));
		if (id >= 31) {
			float j = i - 34.0;
			x = 0.084 * j - 0.116;
			h = (0.57 + 0.093 * seed) / (1.0 + 0.24 * abs(j));
			if (variant_id >= 3) {
				x += 0.271 * sign(j);
			}
		}
		size = vec2((0.196 + seed * 0.271) * h, h);
		base = vec2(x, 0.059);
		angle = (r - 0.5) * 0.53 + 0.17 * sign(x);
	}
	if (shared_stage && kind != DUNE) { size *= vec2(0.81, 0.517); }
	vec2 local = vec2(p.x * 0.5, -p.y) * size;
	aa = vec2(2.0, 1.0) / max(vec2(1.0), size * span * mix(1.0, approach(), depth));
	VERTEX = project_point(base + turn(angle) * local, depth) * span;
}

vec4 sundial() {
	float x = p.x;
	float y = p.y;
	bool needle = kind == OBELISK;
	float body = needle ? max(abs(x) - 0.52 + 0.196 * y, y - 0.849 + 0.371 * abs(x)) : abs(x) + 1.021 * y - 0.951;
	float mask = cover(body, aa.y);
	float spine = x + (needle ? -0.13 : 0.21 + 0.09 * seed) * (0.93 - y);
	float light = smoothstep(-0.007, 0.0, spine);
	float side = mix(0.133, 0.62, light) * (0.71 + 0.29 * depth);
	float courses = needle ? 23.0 : 61.0;
	vec2 wall = vec2(x * (needle ? 3.0 : 42.0), (y + 0.094 * abs(spine)) * courses);
	wall.x += 0.5 * mod(floor(wall.y), 2.0);
	float block = hash21(floor(wall) + seed);
	float grain = noise(p * 347.0);
	float mortar = stroke(fract(wall.y) - 0.5, 0.071, aa.y * courses);
	vec3 ochre = mix(vec3(0.89, 0.16, 0.034), daystar.rgb, 0.48 + 0.31 * grain);
	vec3 stone = ochre * side * (0.39 + 0.216 * block + 0.18 * grain - 0.12 * mortar);
	stone += nightside.rgb * 0.19 * (1.0 - light);
	vec3 gold = flame_color(0.78);
	float line = filament(body, 0.0051, aa.y) + 0.67 * filament(spine, 0.0041, aa.x) * mask;
	float cap = smoothstep(0.771, 0.784, y);
	float sweep = glow_line(y - 0.46 - 0.36 * sin(1.32 * voyage.x + seed), 0.043);
	float panels = step(0.873, block) * (0.34 + 0.66 * sweep);
	vec3 color = (stone + gold * (0.31 * cap + 0.28 * panels)) * mask;
	color += gold * line * 0.36;
	if (needle) {
		float glyph = abs(abs(x + 0.076) - 0.116 * abs(cos(87.2 * y)));
		color += air.rgb * filament(glyph, 0.036, aa.x) * mask * (0.33 + sweep);
	} else {
		float stairs = cover(abs(spine + 0.166 * (0.91 - y)) - (0.096 - 0.089 * y), aa.x);
		float steps = 0.46 + 0.54 * cos(611.0 * y + 0.97 * sin(57.3 * y));
		color += stairs * gold * 0.24 * steps * mask;
		vec2 door = vec2(spine + 0.13, y - 0.136);
		float entrance = box_distance(door, vec2(0.046, 0.087));
		color = mix(color, nightside.rgb * 0.039, cover(entrance, aa.x));
		color += daystar.rgb * filament(entrance, 0.006, aa.x) * 0.53;
	}
	color += streetlight(vec2(x, y - (needle ? 0.85 : 0.93)), aa.x) * 1.58;
	return vec4(color, mask);
}

vec4 ice() {
	float x = p.x;
	float y = p.y;
	float h = 0.926 - 0.282 * abs(x);
	float roof = y - h;
	float edge = abs(x) - (0.516 + 0.34 * y);
	float face = max(edge, roof);
	float mask = cover(face, aa.y);
	float seam = x + 0.19 - 0.31 * y;
	float cut = y - 0.681 - 0.166 * abs(seam);
	float orientation = seam > 0.0 ? 1.0 : -1.0;
	vec2 tex = vec2(x * 2.17, y * 0.84) + seed * 21.24;
	float vein = turbulence(tex * 3.19 - 0.041 * voyage.x);
	float inclusions = turbulence(tex * vec2(7.13, 16.29) + 3.14 * vein);
	float hue = smoothstep(0.136, 0.92, seed - 0.27 * orientation + 0.18 * cos(0.67 * voyage.x));
	vec3 glass = mix(air.rgb, jewel.rgb, hue);
	float facets = (seam < 0.0 ? 0.22 : 0.065) + (cut > 0.0 ? 0.19 : 0.0);
	float inner = filament(vein - inclusions + 0.26, 0.034, aa.y) * 0.23;
	float caustic = 0.196 * square(0.5 + 0.5 * cos(31.6 * vein + 4.69 * y + 0.339 * voyage.x));
	vec3 color = glass * (facets + inner + caustic) * (0.61 + 0.49 * inclusions);
	float glint = glow_line(y - 0.43 - 0.29 * sin(1.06 * voyage.x + 5.1 * seed), 0.061);
	float ribs = filament(seam, 0.037, aa.x) + filament(cut, 0.007, aa.y);
	color += mix(air.rgb, vec3(1.0), 0.74) * ribs * (0.21 + 0.76 * glint);
	color *= mask;
	color += vec3(0.46, 0.91, 1.0) * 0.47 * filament(face, 0.009, aa.y);
	color += streetlight(vec2(x * 0.42, y - 0.926), aa.y) * (0.29 + 0.29 * sin(3.17 * voyage.x + 63.2 * seed));
	return vec4(color, mask * (0.63 + 0.23 * seed));
}

vec4 sand() {
	vec2 q = p * vec2(1.46, 0.8892);
	float u = 0.73 + 0.062 * sin(6.31 * q.x + 15.3 * seed);
	u += 0.034 * sin(17.0 * q.x + seed * 51.0);
	float dist = q.y - u;
	float ripple = noise(vec2(q.x * 137.0 - voyage.x * 0.41, dist * 491.0));
	float ridges = 0.51 + 0.49 * sin(614.0 * (dist + q.x * 0.031) + 2.8 * ripple);
	float sheen = square(0.5 + 0.5 * cos(q.x * 9.67 + 17.17 * seed));
	vec3 base = mix(nightside.rgb * 0.092, daystar.rgb * 0.24, 0.53 * sheen + 0.103 * ridges);
	float mask = cover(dist, aa.y);
	vec3 edge = daystar.rgb * (0.036 + 0.31 * sheen) * glow_line(dist, 0.024);
	return vec4(base * mask + edge, mask);
}

void fragment() {
	vec4 surface;
	if (kind == DUNE) {
		surface = sand();
	} else if (kind == PRISM) {
		surface = ice();
	} else {
		surface = sundial();
	}
	COLOR = vec4(radiance(surface.rgb * (shared_stage ? 0.65 : 1.0), FRAGCOORD.xy), surface.a);
}
