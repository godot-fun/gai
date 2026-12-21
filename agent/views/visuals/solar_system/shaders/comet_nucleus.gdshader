shader_type spatial;
render_mode unshaded, shadows_disabled;

// A tumbling contact binary. Cut the waist in object space so its two lobes
// occlude the coma and the small grains even when seen in silhouette.
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
varying vec3 rock;

varying vec3 facet;

// Irregular shelves in all three dimensions. A projection based only on
// the original sphere would smear the rock near the two ends of the neck.
vec4 corners(vec3 cell) {
	vec4 k = dot(cell, vec3(1.0, 113.0, 241.0)) + vec4(0.0, 1.0, 113.0, 114.0);
	k = fract(k * 0.1031);
	k *= k + 33.33;
	return fract(k * (k + k));
}

float relief(vec3 p) {
	vec3 cell = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	vec4 layers = mix(corners(cell), corners(cell + vec3(0.0, 0.0, 1.0)), t.z);
	vec2 row = mix(layers.xy, layers.zw, t.y);
	return mix(row.x, row.y, t.x);
}

vec3 nucleus(vec3 direction) {
	vec3 p = normalize(direction);
	float saddle = p.x + 0.18 + 0.13 * p.z - 0.074 * p.y;
	float neck = exp(-17.5 * saddle * saddle);
	float shelf = relief(p * 2.7 + 0.34);
	float ridge = relief(p * 7.19 - 0.46);
	float scarp = relief(p * 14.5 + 2.7);
	float plate = 0.22 * (shelf - 0.5) + 0.095 * (ridge - 0.52);
	plate += 0.038 * (scarp - 0.52) - 0.043 * smoothstep(0.56, 0.61, shelf);
	float width = (0.80 + 0.14 * p.x) * (1.0 - 0.41 * neck);
	p.zy *= vec2(width * 0.91, width);
	p.x *= 1.25;
	p.y += 0.135 * sin(3.5 * p.x) + 0.21 * p.x + 0.086 * p.z;
	p.z -= 0.12 * p.x * p.x;
	return p * (1.0 + plate);
}

void vertex() {
	vec3 p = normalize(VERTEX);
	vec3 axis = abs(p.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 u = normalize(cross(axis, p)) * 0.024;
	vec3 v = cross(p, u);
	vec3 dx = nucleus(p + u) - nucleus(p - u);
	vec3 dy = nucleus(p + v) - nucleus(p - v);
	NORMAL = normalize(cross(dx, dy));
	facet = NORMAL;
	rock = nucleus(p);
	VERTEX = rock;
}

float gravel(vec3 p, vec3 w) {
	return dot(w, vec3(texture(field, p.yz).r, texture(field, p.zx).r, texture(field, p.xy).r));
}

void fragment() {
	vec3 p = rock;
	vec3 w = facet * facet;
	w *= w;
	w /= max(dot(w, vec3(1.0)), 0.00001);
	float charcoal = gravel(p * 0.73, w);
	float rockface = gravel(p * 1.87 + 0.066 * charcoal, w);
	float grit = gravel(p * 6.82 + 0.046 * rockface, w);
	float flakes = gravel(p * 21.8 + 0.056 * grit, w);
	float grit_height = 0.52 * rockface + 0.31 * grit + 0.17 * flakes;
	float ice = smoothstep(0.62, 0.94, 0.24 * grit + 0.54 * charcoal + 0.32 * rockface);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 face = normalize(cross(dx, dy));
	if (dot(face, VIEW) < 0.0) {
		face = -face;
	}
	vec3 n = normalize(mix(face, normalize(NORMAL), 0.81));
	vec3 tangent = normalize(dx) * dFdx(grit_height) + normalize(dy) * dFdy(grit_height);
	float amplitude = clamp(0.016 / max(length(dFdx(p)), length(dFdy(p))), 0.62, 6.5);
	n = normalize(n - amplitude * tangent);
	vec3 sun = normalize(VIEW_MATRIX[3].xyz - VERTEX);
	float day = clamp(dot(n, sun), 0.0, 1.0);
	float ambient = smoothstep(0.16, 0.70, grit_height);
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	float fracture = smoothstep(0.32, 0.56, rockface + 0.21 * (grit - 0.5));
	float shadow = 0.19 + 0.39 * ambient + 0.42 * fracture;
	shadow *= 0.70 + 0.30 * smoothstep(0.025, 0.39, abs(p.x + 0.21 + 0.14 * p.z));
	vec3 basalt = mix(vec3(0.25, 0.21, 0.19), vec3(0.61, 0.56, 0.50), grit_height);
	vec3 mineral = mix(basalt, vec3(0.86, 0.91, 0.99), ice);
	vec3 fill = vec3(0.13, 0.22, 0.34) * (0.43 + ambient + 0.64 * edge);
	vec3 direct = vec3(1.24, 1.12, 1.01) * pow(day, 0.73);
	float glint = pow(max(0.0, dot(n, normalize(VIEW + sun))), 33.0) * ice;
	vec3 rim = vec3(0.31, 0.69, 1.0) * edge * (0.11 + 0.28 * day);
	ALBEDO = mineral * shadow * (fill + direct) * (0.57 + 0.91 * grit_height) + glint * 0.47 + rim;
}
