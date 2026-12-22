shader_type spatial;
render_mode unshaded;

uniform float shaft_angle;
#include "res://agent/views/visuals/black_rubiks_cube/StudioRig.gdshaderinc"
uniform float carrier;
uniform float axle;
uniform float pitch;
uniform float pulse = 1.0;
uniform float drive;
varying vec2 plane;
varying vec3 tangent;
varying vec3 radial;

void vertex() {
	plane = VERTEX.xy;
	float r = length(plane);
	vec2 arm = plane / r;
	tangent = normalize(mat3(MODELVIEW_MATRIX) * vec3(-arm.y, arm.x, 0.0));
	radial = normalize(mat3(MODELVIEW_MATRIX) * vec3(arm, 0.0));
	// Serrations cut into the wall as well as the top of the crown.
	float flute = cos(atan(plane.y, plane.x) * 54.0);
	float depth = smoothstep(0.321, 0.334, r) * 0.0038 * (1.0 - flute);
	VERTEX.xy -= arm * depth;
	VERTEX.z -= 0.53 * depth;
}

float band(float s, float a, float b, float aa) {
	return smoothstep(a - aa, a + aa, s) * (1.0 - smoothstep(b - aa, b + aa, s));
}

// Two overlapping rows of circular tool marks in the well. The light
// follows the grooves while the shadows of the planets travel over them.
vec3 engine_turning(float r, float angle, float aa, vec3 h) {
	float row = smoothstep(0.225 - aa, 0.226 + aa, r);
	float station = angle * 46.0 / TAU + 0.5 * row;
	float side = (fract(station + 0.5) - 0.5) * r * TAU / 46.0;
	vec2 q = vec2(r - mix(0.219, 0.247, row), side);
	float radius = length(q);
	vec2 axis = vec2(dot(h, radial), dot(h, tangent));
	float fan = abs(dot(q / max(radius, 0.0001), axis / max(length(axis), 0.02)));
	float detail = 1.0 - smoothstep(0.001, 0.006, aa);
	float circles = sin(radius * 3500.0) * (1.0 - smoothstep(0.0006, 0.0017, aa));
	float light = 0.71 + 0.29 * dot(h, radial) + detail * (0.51 * pow(fan, 4.0) + 0.09 * circles);
	float phase = mod(angle - carrier + pitch * 0.5, pitch) - pitch * 0.5;
	vec2 local = r * vec2(cos(phase), sin(phase));
	float shade = smoothstep(0.042, 0.062, length(local - vec2(axle, 0.0)));
	float well = band(r, 0.203, 0.264, 0.012);
	vec3 c = vec3(0.119, 0.146, 0.183) * light * (0.47 + 0.53 * shade);
	c += vec3(0.31, 0.25, 0.16) * band(r, 0.256, 0.258, aa) * shade * detail;
	c *= 1.0 - 0.65 * band(r, 0.252, 0.255, aa);
	return c * (0.29 + 0.71 * well);
}

void fragment() {
	float r = length(plane);
	float angle = atan(plane.y, plane.x);
	float aa = max(length(fwidth(plane)) * 0.48, 0.00022);
	float detail = 1.0 - smoothstep(0.006, 0.014, aa);
	float cut = sin(54.0 * angle) * smoothstep(0.321, 0.334, r);
	vec3 n = normalize(NORMAL + tangent * 0.83 * cut);
	vec3 ray = normalize(reflect(-VIEW, n) + vec3(light_shift, 0.0));
	vec3 h = normalize(VIEW + vec3(vec2(-0.68, 0.76) - light_shift, 0.48));
	float shade = smoothstep(-0.63, 0.49, ray.y - 0.48 * ray.x);
	float spec = 1.0 - smoothstep(0.022, 0.19, abs(ray.x - ray.y * 0.58 + 0.28));
	float rim = 1.0 - smoothstep(0.018, 0.21, abs(ray.z + 0.28 * ray.x + 0.43));
	float turn = pow(1.0 - clamp(abs(dot(tangent, h)), 0.0, 1.0), 4.0);
	float light = 0.26 + 0.29 * shade + 0.59 * spec + 0.49 * rim + 0.71 * turn;
	vec3 nickel = vec3(0.65, 0.722, 0.804);
	vec3 copper = vec3(0.931, 0.625, 0.316);
	float brush = sin(r * 2465.0) * (1.0 - smoothstep(0.0007, 0.0023, aa));
	vec3 metal = nickel * (0.40 + 0.41 * band(r, 0.321, 0.325, aa));
	metal = mix(metal, copper, band(r, 0.29, 0.305, aa));
	metal = mix(metal, nickel, band(r, 0.285, 0.29, aa));
	metal *= light * (1.0 + 0.08 * brush);
	metal *= 1.0 - 0.61 * band(r, 0.296, 0.298, aa) * detail;
	metal *= 1.0 - 0.60 * smoothstep(0.20, 0.94, cos(54.0 * angle)) * smoothstep(0.32, 0.334, r);
	metal += vec3(0.43, 0.414, 0.37) * pow(max(dot(n,h), 0.0), 89.0);
	// Indexes stay on the fixed rim. Two opposed markers are keyed to the input.
	float phase = angle - shaft_angle;
	float tick = smoothstep(0.37, 0.88, cos(108.0 * angle));
	float major = smoothstep(0.986, 0.999, cos(12.0 * angle));
	float mark = band(r, 0.311 - 0.002 * major, 0.317 + 0.002 * major, aa) * tick;
	float index = smoothstep(0.993, 0.9995, cos(2.0 * phase));
	float engaged = 0.28 * sin(PI * pulse) + 0.19 * drive;
	vec3 dial = vec3(0.048, 0.061, 0.088) * (0.74 + 0.42 * light);
	dial += (0.20 + 0.80 * detail) * mark * mix(nickel * 0.87, copper * 1.36, major);
	dial += copper * (1.23 + engaged) * index;
	metal = mix(metal, dial, band(r, 0.307, 0.32, aa));
	if (r < 0.286) {
		vec3 bed = engine_turning(r, angle, aa, h);
		metal = mix(metal, bed, smoothstep(0.168 - aa, 0.17 + aa, r));
		metal += copper * (0.53 + 0.58 * light) * band(r, 0.139, 0.145, aa);
	}
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 panel = studio_return(reflect(-VIEW, n), world, 0.32, vec3(0.0));
	ALBEDO = metal * 0.953 + panel * (metal * 0.29 + 0.081);
}
