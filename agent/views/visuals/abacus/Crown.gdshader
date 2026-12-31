shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

// One socket per rod, each carrying a central quill and two smaller
// articulated vanes. The long axis of a resting quill points away from the eye
// into the back of the wheel. All 27 share one continuous metal skin.
uniform float contact;
uniform float polarity = 1.0;
uniform float rim;
uniform float deployment;

varying flat float center;
varying flat float elapsed;
varying flat float sector;
varying flat float extension;
varying vec2 cell;

vec3 feather(vec2 uv, float side, float primary, float open, float age, float phi) {
	float t = clamp(uv.y, 0.0, 1.0);
	float edge = cos(TAU * uv.x);
	float face = sin(TAU * uv.x);
	float breadth = pow(max(0.0, sin(PI * pow(t, 0.83))), 0.61);
	float collar = exp(-pow(abs(t - 0.21) * 22.0, 2.0));
	float waist = 0.31 * exp(-pow(abs(t - 0.46) * 9.0, 2.0));
	float swell = (0.354 + 0.263 * primary) * (breadth * (1.04 - waist) + 0.11 * collar);
	float width = edge * swell;
	float relief = face * breadth * (0.053 + 0.1 * (1.0 - abs(edge)) + 0.058 * collar);
	float lengthwise = (1.98 + 0.77 * primary) * t;

	float hinge = 0.154 + 1.94 * (1.0 - open);
	float yaw = side * (0.07 + 0.356 * open) + polarity * (0.86 * (1.0 - open) + 0.058 * t);
	float roll = side * 0.17 + polarity * (1.31 * (1.0 - open) + 0.17 * t);
	roll += 0.073 * sin(age * 7.3 + 1.4 * phi) * open;
	vec3 radial = vec3(sin(phi), -cos(phi), 0.0);
	vec3 tangent = vec3(cos(phi), sin(phi), 0.0);
	vec3 normal = vec3(0.0, 0.0, 1.0);
	vec3 base = (rim - 0.39) * radial - (0.39 + 0.2 * abs(side)) * normal;
	vec3 forward = radial * cos(yaw) + tangent * sin(yaw);
	vec3 along = forward * cos(hinge) - normal * sin(hinge);
	vec3 crosswise = tangent * cos(yaw) - radial * sin(yaw);
	vec3 up = normal * cos(hinge) + forward * sin(hinge);
	float bow = sin(PI * t) * (0.14 * side - 0.12 * polarity * primary);
	vec2 plane = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * vec2(width, relief);
	return base + along * lengthwise + crosswise * (plane.x + bow) + up * (plane.y + 0.146 * sin(PI * t));
}

void vertex() {
	float id = float(INSTANCE_ID);
	float side = mod(id, 3.0) - 1.0;
	sector = floor(id / 3.0) - 4.0;
	center = 1.0 - abs(side);
	float a = (sector + side * 0.123) * (TAU / 9.0);
	// Two waves start at the clasp and meet at the middle spindle.
	float delay = 0.054 + (4.0 - abs(sector)) * 0.019 + 0.047 * abs(side);
	elapsed = max(0.0, contact - delay);
	float flight = 1.0 - exp(-10.3 * elapsed) * (cos(17.8 * elapsed) + 0.579 * sin(17.8 * elapsed));
	extension = flight * deployment;
	vec3 plate = feather(UV, side, center, extension, elapsed, a);
	vec3 u = feather(UV + vec2(0.001, 0.0), side, center, extension, elapsed, a) - feather(UV - vec2(0.001, 0.0), side, center, extension, elapsed, a);
	vec3 v = feather(UV + vec2(0.0, 0.001), side, center, extension, elapsed, a) - feather(UV - vec2(0.0, 0.001), side, center, extension, elapsed, a);
	NORMAL = normalize(cross(u, v) + vec3(0.0, 0.0, 0.0000001));
	cell = vec2(cos(TAU * UV.x), UV.y);
	VERTEX = plate;
}

float thread(float distance_to_edge, float width, float pixel) {
	return 1.0 - smoothstep(width - 0.46 * pixel, width + 0.75 * pixel, abs(distance_to_edge));
}

void fragment() {
	if (extension < 0.035) { discard; }
	float t = cell.y;
	float x = abs(cell.x);
	float pixel = max(0.0006, fwidth(cell.x) + 0.52 * fwidth(t));
	// Enamel in an almond bezel, a central ridge and paired barbs.
	float y = 4.38 * (t - 0.618);
	float eye = length(vec2(x, y));
	float sharp = x + 0.57 * abs(y) + 0.26 * y * y;
	float lip = thread(x - 0.76, 0.031, pixel);
	float fluting = thread(x - 0.59, 0.018, pixel) * 0.72;
	float rib = thread(x, 0.069, pixel) + 0.67 * thread(x - 0.169, 0.013, pixel);
	float split = 1.0 - smoothstep(0.35, 0.62, sharp);
	float frame = thread(sharp - 0.52, 0.038, pixel) + thread(sharp - 0.41, 0.016, pixel);
	float mounting = thread(eye - 0.298, 0.024, pixel) * center;
	float barb = abs(fract(16.0 * t - 1.21 * x + 0.55 * x * x) - 0.5);
	float comb = thread(barb, 0.073, 1.53 * pixel) * smoothstep(0.075, 0.48, x);
	float trim = max(lip + fluting, max((1.0 - split) * (rib + 0.31 * comb), frame + mounting));
	trim += smoothstep(0.85, 0.97, x) + smoothstep(0.886, 0.998, t);
	trim += 1.0 - smoothstep(0.21, 0.23, t);
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	vec3 r = reflect(-VIEW, n);
	float ray = 0.5 + 0.5 * cos(1.3963 * sector - contact * 4.82 - t * 3.64);
	float glint = exp(-17.6 * abs(t - 5.41 * (elapsed - 0.101)));
	float polish = 0.72 + 0.21 * ray + 0.21 * center;
	float flash = sparkle(r, vec3(-0.11, 0.75, 0.52), 34.0);
	vec3 metal = mix(brass(n, r, polish), vec3(1.0, 0.70, 0.28), 0.31);
	vec3 enamel = mix(vec3(0.008, 0.051, 0.113), vec3(0.039, 0.61, 0.57), (0.3 + 0.53 * ray) * (1.0 - x * 0.61));
	enamel *= 0.76 + 0.24 * dot(n, normalize(vec3(-0.6, 0.44, 0.69))) + 0.32 * comb;
	enamel += vec3(0.46, 0.98, 0.91) * flash * 0.61;
	vec3 color = mix(enamel, metal, clamp(trim, 0.0, 1.0));
	if (center > 0.5 && eye < 0.24) {
		vec2 stone = vec2(cell.x, y) / 0.24;
		float halo = exp(-9.3 * abs(length(stone) - 0.78));
		float spot = pow(max(0.0, 1.0 - length(stone - vec2(-0.18, 0.36))), 7.0);
		color = mix(vec3(0.24, 0.013, 0.021), vec3(1.0, 0.16, 0.021), 0.38 + 0.47 * halo + 0.19 * ray);
		color += vec3(1.0, 0.78, 0.53) * (1.41 * spot + 0.21 * halo);
	}
	color += vec3(1.0, 0.78, 0.31) * glint * (0.69 + 0.73 * trim);
	color += vec3(1.0, 0.91, 0.62) * pow(max(0.0, 1.0 - dot(n, VIEW)), 3.0) * 0.62;
	color *= smoothstep(0.13, 0.65, extension) * (0.41 + 0.59 * smoothstep(0.12, 0.42, t));
	ALBEDO = color;
}
