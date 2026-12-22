shader_type spatial;
render_mode unshaded;

// X drives the inner wheel, Y the bridge, Z is the absolute pinion angle.
// Pivot UVs allow all 12 moving parts and the static ring to share a draw.
uniform vec3 angles;
#include "res://agent/views/visuals/black_rubiks_cube/StudioRig.gdshaderinc"
uniform float axle;
uniform float pitch;
varying vec3 point;
varying vec3 axis_x;
varying vec3 axis_y;
varying vec2 metal_uv;
varying flat float pinion;

mat2 rotation(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c,s), vec2(-s,c));
}

void vertex() {
	bool planet = dot(UV2, UV2) > 0.01 && dot(UV2, UV2) < 0.5;
	pinion = planet ? 1.0 : 0.0;
	mat2 carrier = rotation(angles.y);
	mat2 wheel = planet ? rotation(angles.z) : rotation(dot(UV2, angles.xy));
	vec2 pivot = planet ? UV2 : vec2(0.0);
	VERTEX.xy = carrier * pivot + wheel * (VERTEX.xy - pivot);
	NORMAL.xy = wheel * NORMAL.xy;
	point = VERTEX;
	metal_uv = VERTEX.xy - carrier * pivot;
	axis_x = normalize(MODELVIEW_MATRIX[0].xyz);
	axis_y = normalize(MODELVIEW_MATRIX[1].xyz);
}

float strip(float d, float width) {
	return 1.0 - smoothstep(width * 0.24, width, abs(d));
}

float tool_mark(float radius) {
	return fract(52.982 * fract(radius * 0.06711));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 ray = normalize(reflect(-VIEW, n) + vec3(light_shift, 0.0));
	vec3 half_v = normalize(VIEW + vec3(vec2(-0.63, 0.76) - light_shift, 0.46));
	vec2 panel = vec2(dot(half_v, axis_x), dot(half_v, axis_y));
	float r = length(point.xy);
	float depth = point.z;
	float aa = max(0.00016, 0.5 * length(fwidth(point.xy)));
	float detail = 1.0 - smoothstep(0.00095, 0.0049, aa);
	float polar = mod(atan(point.y, point.x) - angles.y + pitch * 0.5, pitch) - pitch * 0.5;
	vec2 local = r * vec2(cos(polar), sin(polar));
	float pivot = length(local - vec2(axle, 0.0));
	float tool = 1.0 - smoothstep(0.05, 0.18, abs(COLOR.a - 0.5));
	float turn = clamp(abs(dot(panel / max(length(panel), 0.03), metal_uv / max(length(metal_uv), 0.001))), 0., 1.);
	float gloss = tool * (0.52 * pow(turn, 9.0) + 0.32 * pow(1.0 - turn, 6.0));
	float run = mix(UV.x, length(UV), tool);
	float trace = run * 1767.0;
	float groove = (mix(tool_mark(floor(trace)), tool_mark(floor(trace) + 1.0), fract(trace)) - 0.5);
	groove *= 1.0 - smoothstep(0.00017, 0.00075, aa);
	float strip1 = strip(ray.y - ray.x * 0.61 + 0.13, 0.29);
	float strip2 = strip(ray.x + ray.y * 0.45 + 0.31, 0.13);
	float light = 0.31 + 0.42 * smoothstep(-0.8, 0.78, ray.y - 0.71 * ray.x) + 0.24 * strip1 + 0.29 * strip2;
	vec2 unit = point.xy / r;
	float sweep = dot(unit, panel) + 0.24 * dot(vec2(-unit.y, unit.x), panel);
	light *= 0.73 + 0.30 * sin(5.3 * sweep);
	light += gloss + 0.16 * groove + 0.24 * strip(sweep - 0.37, 0.09);
	float spec = pow(max(0., dot(n, half_v)), 51.);
	vec3 surface = COLOR.rgb * light + vec3(0.59, 0.66, 0.75) * (spec + 0.21 * strip(ray.x + 0.47 * ray.y, 0.13));
	surface += vec3(0.44, 0.28, 0.16) * strip(ray.y + 0.29 * ray.x + 0.45, 0.078) * COLOR.r;
	surface *= 0.56 + 0.44 * smoothstep(0.026, 0.037, depth);
	if (depth < 0.0385) {
		// The metal darkens at both mesh points. A narrow return from
		// the other wheel skims the tips where the clearance opens again.
		float outer = smoothstep(0.246, 0.281, r);
		float inner = 1.0 - smoothstep(0.176, 0.209, r);
		float mesh = (inner + outer) * (1.0 - smoothstep(0.032, 0.074, abs(local.y)));
		float satin = sin(8.9 * turn + 0.73 * ray.x - 0.97 * ray.y);
		surface *= 1.0 - 0.42 * mesh;
		surface *= mix(1.0, 0.83 + 0.27 * satin + 0.11 * smoothstep(0.036, 0.051, pivot), pinion * tool);
		surface += vec3(0.24, 0.142, 0.068) * mesh * (1.0 - tool) * (1.0 - pinion);
		surface += vec3(0.131, 0.162, 0.197) * mesh * (1.0 - tool) * pinion;
		// The steel fork occludes the planet below, with a penumbra that
		// opens up across the drilled windows of the moving carrier.
		float web = abs(local.x + abs(local.y) * 0.67 - 0.222);
		float fork = 1.0 - smoothstep(0.003, 0.015, web);
		float shade = 1.0 - smoothstep(0.017, 0.026, pivot);
		shade = max(shade, fork * (1.0 - smoothstep(0.03, 0.046, abs(local.y))));
		shade = max(shade, 1.0 - smoothstep(0.003, 0.011, abs(r - 0.196)));
		surface *= 1.0 - 0.63 * shade;
	} else if (depth > 0.047 && pivot < 0.010) {
		surface *= vec3(0.53, 0.611, 0.708);
		surface += vec3(0.58, 0.68, 0.79) * strip(sweep + 0.27, 0.1) * 0.48;
	}
	float seat = smoothstep(0.168, 0.18, r) * (1.0 - smoothstep(0.272, 0.287, r));
	surface *= 0.44 + 0.56 * seat;
	// A turned relief line separates the spoke roots from the teeth.
	float line = strip(length(metal_uv) - 0.0348, 0.00068) * detail;
	surface *= 1.0 - 0.5 * tool * line;
	float peak = max(surface.r, max(surface.g, surface.b));
	surface /= 1.0 + 0.89 * max(peak - 0.756, 0.0);
	// At normal overlay sizes the teeth are narrower than a pixel.
	vec3 average = mix(vec3(0.153, 0.183, 0.218), vec3(0.53, 0.366, 0.192), clamp(2.4 * (COLOR.r - COLOR.b), 0.0, 1.0));
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 silk = studio_return(reflect(-VIEW, n), world, 0.31, vec3(0.0));
	ALBEDO = mix(average, surface, 0.46 + 0.54 * detail) * 0.951 + silk * COLOR.rgb * 0.44;
}
