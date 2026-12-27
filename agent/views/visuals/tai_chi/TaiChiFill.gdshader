shader_type canvas_item;
render_mode unshaded;

uniform float opacity : hint_range(0.0, 1.0) = 0.58;
uniform vec4 accent : source_color;
uniform float elapsed;
uniform float birth_rotation = 0.0;
uniform float wetting = 1.0;
uniform vec2 lamp_dir = vec2(-0.62, -0.78);

// The quad includes a transparent margin for the reflected light outside the disc.
uniform float extent = 1.16;

float grain(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float pigment(vec2 p) {
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	vec2 cell = floor(p);
	return mix(mix(grain(cell), grain(cell + vec2(1.0, 0.0)), f.x),
		mix(grain(cell + vec2(0.0, 1.0)), grain(cell + 1.0), f.x), f.y);
}


void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * extent;
	// Turn the jade inside its socket while the pearl trajectories still
	// depend on the rect. Resizing never rotates the layout bounds.
	vec2 axis = vec2(cos(birth_rotation), sin(birth_rotation));
	p = vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
	float pixel = length(dFdx(p));
	float aa = pixel * 0.65;
	float r = length(p);
	float rim = 1.0 - r;
	float disc = smoothstep(-aa, aa, rim);
	vec2 top = p + vec2(0.0, 0.5);
	vec2 bottom = p - vec2(0.0, 0.5);
	float a = length(top);
	float b = length(bottom);
	// Join the right and left semicircles along their common tangent.
	float divider = p.x > 0.0 ? 0.5 - a : b - 0.5;
	float yang = smoothstep(-aa, aa, divider);
	float eye = min(a, b) - 0.105;
	float pupil = 1.0 - smoothstep(-aa, aa, eye);
	float light = mix(yang, 1.0 - yang, pupil);

	// Streamlines follow each lobe and bend back along the outer boundary.
	vec2 v = mix(bottom, top, yang);
	float d = length(v);
	float angle = atan(v.y, v.x + 0.00001);
	float phase = angle + 8.0 * d - elapsed * 0.52;
	float detail = 1.0 - smoothstep(0.008, 0.037, pixel);
	vec2 turn = vec2(cos(phase), sin(phase));
	vec2 flow = turn * d;
	float cloudy = pigment(flow * 5.3) + 0.47 * pigment(flow * 13.0 + 2.7);
	float pooled = pigment(flow * 26.0 + cloudy * 2.23);
	float stone = cloudy * 0.71 + 0.35 * pooled;
	float path = d + 0.049 * turn.y + 0.017 * sin(phase * 3.0 + d * 13.0);
	path += (stone - 0.64) * 0.039 + 0.007 * sin(pooled * 4.0);
	float silk = sin(path * 93.0 + sin(phase * 5.0)) * 0.5 + 0.5;
	float strands = (0.5 + 0.5 * cos(path * 36.0)) * (0.38 + 0.62 * silk * silk) * detail;
	float sheen = 0.5 + 0.5 * dot(p, lamp_dir);
	vec3 teal = mix(vec3(0.04, 0.52, 0.56), accent.rgb, 0.38);
	vec3 ink = mix(vec3(0.006, 0.018, 0.033), teal, 0.03 + 0.26 * strands + 0.16 * stone * stone);
	vec3 paper = mix(vec3(1.0, 0.986, 0.916), teal, 0.33 - 0.28 * sheen + 0.11 * strands - 0.084 * stone);
	vec3 body = mix(ink, paper, light);

	// Analytic normals make the outer lip, S-cut and inset pearls share one
	// fixed world-space light, even as the whole emblem turns in its socket.
	vec2 radial = p / max(r, 0.0001);
	vec2 pearl = a < b ? top : bottom;
	vec2 away = pearl / max(min(a, b), 0.0001);
	vec2 slope = p.x > 0.0 ? -top / max(a, 0.0001) : bottom / max(b, 0.0001);
	float edge = min(abs(eye), min(abs(divider), abs(rim)));
	vec2 cut = edge == abs(eye) ? -sign(eye) * away : radial;
	if (edge == abs(divider)) {
		cut = -sign(divider) * slope;
	}
	float bevel = exp(-edge * 38.0);
	vec2 tilt = radial * 0.37 + cut * bevel * 1.8;
	tilt = mix(tilt, pearl * 9.6, pupil);
	vec3 normal = normalize(vec3(tilt, 1.0));
	vec3 lamp = normalize(vec3(lamp_dir, 0.92));
	float diffuse = max(dot(normal, lamp), 0.0);
	float specular = pow(max(0.0, dot(normal, normalize(lamp + vec3(0.0, 0.0, 1.0)))), 64.0);
	float outer_light = pow(max(0.0, 1.0 - normal.z), 2.0);
	vec3 glint = mix(teal, vec3(1.0), 0.54);
	body *= 0.79 + 0.26 * diffuse;
	body += glint * (outer_light * 0.83 + specular * (0.12 + 0.51 * pupil));
	body += (grain(floor(p * 185.0)) - 0.5) * 0.036 * detail;

	// Dust breaks up the mineral seams; continuous wire is reserved for the
	// structural joins so the symbol remains readable when it shrinks.
	float dust = grain(floor(p * 112.0));
	float seam = abs(fract(path * 3.6 + 0.038 * sin(4.0 * phase)) - 0.5);
	float gilding = 1.0 - smoothstep(0.0, 0.014 + pixel * 2.0, seam);
	float flakes = smoothstep(0.77, 1.0, dust) * exp(-seam * 9.0);
	float gleam = smoothstep(-0.5, 0.72, sin(phase * 2.0 + d * 17.0 + cloudy));
	float inlay = (gilding * (0.52 + dust * 0.48) + flakes) * gleam;
	inlay *= smoothstep(0.015, 0.1, edge) * detail * (1.0 - pupil);
	vec3 leaf = mix(vec3(0.84, 0.48, 0.13), vec3(1.0, 0.94, 0.66), dust);
	body = mix(body, leaf, clamp(inlay, 0.0, 1.0) * (0.99 - 0.23 * light));
	float eyelet = 1.0 - smoothstep(0.001, 0.0035 + pixel, abs(eye - 0.023));
	float braid = 1.0 - smoothstep(0.002, 0.004 + pixel, edge);
	float flash = pow(abs(dot(cut, lamp_dir)), 5.0);
	vec3 wire = mix(vec3(0.64, 0.32, 0.075), vec3(1.0, 0.96, 0.70), 0.17 + 0.65 * flash + dust * 0.18);
	body = mix(body, wire, max(braid, eyelet) * detail);
	float keyline = 1.0 - smoothstep(0.0, pixel * 1.36, abs(rim));
	body = mix(body, mix(glint, wire, detail), keyline * 0.94);
	float halo = 0.38 * exp(-abs(rim) * 24.0) * (1.0 - smoothstep(1.09, extent, r));
	// Both ink pools originate at the eyes and meet along the divider.
	float front = wetting * 1.68 - d - 0.055 * sin(phase * 3.0) - 0.09 * pooled - dust * 0.018;
	float loaded = smoothstep(-0.12, 0.11, front);
	float edge_light = exp(-abs(front) * 30.0) * (1.0 - wetting);
	body = mix(body, leaf, edge_light);
	COLOR *= vec4(mix(accent.rgb, body, disc), opacity * mix(halo, 1.0, disc) * loaded);
}
