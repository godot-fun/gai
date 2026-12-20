shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"

// The curtain travels with the particles. Both endpoints are stable
// throughout the cut; it never sees the swap of the underlying scenery.
float filament(float d, float width, float px) {
	float w = max(width, px);
	return exp(-abs(d) / w) * width / w;
}

float beam(float d, float px) {
	return 0.58 * filament(d, 0.0017, px) + 0.19 * exp(-abs(d) * 119.0) + 0.066 * exp(-abs(d) * 21.0);
}

vec3 tissue(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	vec3 color = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float lane = float(i);
		float a = 1.86 * lane + 0.73 * u;
		float width = 0.089 + 0.067 * sin(p.x * n - a - 2.1 * u);
		float y = p.y - 0.261 * sin(p.x * (1.84 + n * 0.29) + a);
		float v = y / width;
		float f = 0.5 + 0.5 * sin(2.71 * p.x - 1.14 * lane + 1.41 * u);
		vec3 hue = mix(from, to, f);
		float threads = 0.5 + 0.5 * sin(31.7 * v + 2.54 * sin(8.31 * p.x + u) + u * 6.71);
		float strand = 0.063 * (0.147 + 0.853 * pow(threads, 5.0)) * exp(-abs(v));
		strand += 0.276 * beam(y - 0.71 * width, px);
		color += hue * strand * width * 6.71;
	}
	return color;
}

vec3 aperture(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float a = atan(p.y, p.x + 0.000001);
	float r = length(p);
	float theta = (a + 0.47 * u + 1.31 * r) * n;
	float span = 0.417 + 0.071 * sin(1.91 * u);
	float d = r - span - 0.11 * cos(theta);
	float corona = beam(d, px) + 0.41 * beam(d + 0.017 * sin(3.0 * theta), px);
	float echo = 0.31 * beam(r - span - 0.086 * cos(theta - 0.83 * u - 2.11), px);
	vec3 hue = mix(from, to, 0.5 + 0.5 * sin(theta + u));
	return hue * (corona + echo) * (0.29 + 0.16 * cos(theta));
}

vec3 parallax(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float y = abs(p.y);
	float z = 1.0 / max(0.016, y);
	float x = p.x * z * n * 0.31 - 0.61 * u;
	float depth = z * 0.711 + 2.14 * u;
	float grid = abs(fract(x) - 0.5) * y;
	float horizontal = abs(fract(depth) - 0.5) * y * y;
	float fade = smoothstep(0.087, 0.29, y);
	float cell = hash21(floor(vec2(x, depth)));
	vec3 hue = mix(from, to, 0.5 + 0.5 * sin(depth + u));
	float frame = beam(grid, px) + 0.53 * beam(horizontal, px);
	return hue * (frame * fade * (0.059 + 0.37 * cell) + 0.038 * exp(-abs(y - 0.196) * 8.6));
}

vec3 hoops(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float r = length(p);
	float a = atan(p.y, p.x + 0.000001);
	float b = n * a + 2.17 * u;
	float radial = 1.0 + 0.37 * cos(b + 6.41 * r);
	float wave = log(max(0.033, r)) * (1.7 + 0.24 * n) - 1.47 * u;
	float line = abs(fract(wave) - 0.5) * r;
	float ribs = abs(sin(b + wave)) * r * 0.147;
	vec3 hue = mix(from, to, 0.51 + 0.49 * sin(wave + b));
	return hue * radial * (0.291 * beam(line, px) + 0.17 * beam(ribs, px)) * smoothstep(0.146, 0.37, r);
}

vec3 tidal_bore(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float r = length(p);
	float a = atan(p.y, p.x + 0.000001);
	vec2 q = turn(2.47 * u - 2.14 * log(r + 0.143)) * p;
	float warp = turbulence(q * vec2(4.1, 7.1) + vec2(u, 0.0));
	float arm = sin(n * (a - 0.41 * u) - 9.63 * r + 3.7 * warp);
	float ray = turbulence(q * 17.6 + 5.19 * warp);
	float veil = exp(-abs(arm) * 3.74) * ray * ray;
	vec3 hue = mix(from, to, smoothstep(-0.56, 0.56, q.x));
	return hue * (0.023 + 0.61 * veil + 0.23 * beam(arm * 0.061, px) * ray) * smoothstep(0.096, 0.354, r);
}

vec3 pinions(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float x = abs(p.x);
	float y = p.y + 0.136 * cos(4.17 * x + u * 1.913);
	float theta = (x - y * 0.351) * (n + 3.11) - 1.79 * u;
	float gas = noise(vec2(theta * 7.17, u + 4.1 * y));
	float ribbon = y - 0.071 * sin(theta) - 0.051 * gas;
	float depth = exp(-abs(ribbon) * 12.71 + 1.63 * gas);
	float veil = 0.51 + 0.49 * sin(theta * 7.1 + 11.74 * y);
	vec3 pigment = mix(from, to, 0.51 + 0.49 * sin(theta * 0.47));
	return pigment * (0.061 * depth * veil + 0.29 * beam(ribbon, px)) * smoothstep(0.173, 0.438, x);
}

vec3 lattice(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	vec3 color = vec3(0.0);
	for (int j = 0; j < 4; j++) {
		float i = float(j);
		vec2 q = turn((u + i) * 0.371) * p;
		float r = length(q);
		float a = atan(q.y, q.x + 0.000001);
		float step_angle = TAU / (n + i);
		float d = r * cos(mod(a + 0.5 * step_angle, step_angle) - 0.5 * step_angle);
		d -= 0.317 + 0.113 * i + 0.043 * sin(i * 2.27 + u);
		vec3 hue = mix(from, to, i * 0.333);
		color += hue * (0.36 * beam(d, px) + 0.137 * beam(d + 0.01, px));
	}
	return color;
}

vec3 spindle(vec2 p, float u, float n, vec3 from, vec3 to, float px) {
	float r = length(p);
	float a = atan(p.y, p.x + 0.000001);
	float theta = n * (a + u * 0.54 * sign(p.x) * abs(p.x));
	float star = abs(sin(theta + r * 14.1) * r);
	float x = abs(p.x);
	float arc = abs(p.y) - x * (0.267 + 0.14 * cos(n * x + u));
	float rush = exp(-abs(x - 0.38 - 0.13 * sin(u)) * 4.46);
	vec3 hue = mix(from, to, 0.5 + 0.5 * sin(a * 3.0 - u));
	return hue * rush * (0.59 * beam(arc, px) + 0.36 * beam(star * 0.114, px));
}

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	float n = path_order();
	float u = (transition - 0.5) * 4.17;
	float alpha = smoothstep(0.011, 0.437, transition) * (1.0 - smoothstep(0.563, 0.989, transition));
	alpha *= 1.0 - smoothstep(0.0, 0.5, completion);
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	p = turn(0.67 * (act.z - 0.5) + 0.15 * u + 1.57 * portrait_amount()) * p;
	vec3 cold = mix(vec3(0.031, 0.86, 1.0), vec3(0.47, 0.057, 1.0), act.z);
	vec3 hot = mix(vec3(1.0, 0.073, 0.47), vec3(1.0, 0.614, 0.147), next_act.z);
	int style = path_id % 8;
	vec3 color;
	if (style == 0) { color = tissue(p, u, n, cold, hot, px); }
	else if (style == 1) { color = aperture(p, u, n, cold, hot, px); }
	else if (style == 2) { color = parallax(p, u, n, cold, hot, px); }
	else if (style == 3) { color = hoops(p, u, n, cold, hot, px); }
	else if (style == 4) { color = tidal_bore(p, u, n, cold, hot, px); }
	else if (style == 5) { color = pinions(p, u, n, cold, hot, px); }
	else if (style == 6) { color = lattice(p, u, n, cold, hot, px); }
	else { color = spindle(p, u, n, cold, hot, px); }
	color *= (1.0 - smoothstep(0.26, 0.769, length(UV - 0.5)));
	COLOR = vec4(color * alpha * 0.613, 0.0);
}
