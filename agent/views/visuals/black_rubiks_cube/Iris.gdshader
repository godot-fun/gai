shader_type spatial;
render_mode unshaded;

// An inner vertex follows the intersection of two adjacent tangent lines.
// UV2 holds the radial direction of the fixed pin on the same edge.
uniform vec2 corner;
#include "res://agent/views/visuals/black_rubiks_cube/StudioRig.gdshaderinc"
uniform float pivot_radius;
uniform float pitch;
varying vec2 point;
varying vec2 leading;
varying vec2 trailing;
varying vec2 edge;
varying vec3 tangent;
varying vec3 across;
varying float wall;

vec2 rotate_by(vec2 p, vec2 axis) {
	return vec2(p.x * axis.x - p.y * axis.y, p.y * axis.x + p.x * axis.y);
}

void vertex() {
	vec2 pin = normalize(UV2);
	vec2 first = rotate_by(pin, vec2(cos(pitch * UV.x), -sin(pitch * UV.x)));
	vec2 next = vec2(cos(pitch), sin(pitch));
	leading = rotate_by(corner, first);
	trailing = rotate_by(leading, next);
	edge = normalize(pivot_radius * first - leading);
	wall = 1.0 - NORMAL.z;
	NORMAL = mix(NORMAL, vec3(edge.y, -edge.x, 0.0), wall);
	VERTEX.xy = mix(rotate_by(corner, pin), pivot_radius * pin, UV.y);
	point = VERTEX.xy;
	tangent = normalize(mat3(MODELVIEW_MATRIX) * vec3(edge, 0.0));
	across = normalize(cross(mat3(MODELVIEW_MATRIX)[2], tangent));
}

float side(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

void fragment() {
	float aa = clamp(length(fwidth(point)) * 0.47, 0.00022, 0.014);
	vec2 next = vec2(cos(pitch), sin(pitch));
	float left = abs(side(point - leading, edge));
	float right = abs(side(point - trailing, rotate_by(edge, next)));
	float stop = abs(side(point - leading, normalize(trailing - leading)));
	float r = length(point);
	// The blue-black oxide leaves are ground parallel to the cutting edge.
	vec3 n = normalize(NORMAL - 0.053 * across);
	vec3 h = normalize(VIEW + vec3(vec2(-0.58, 0.76) - light_shift, 0.39));
	float lobe = pow(max(0.0, 1.0 - abs(dot(h, tangent))), 4.0);
	float sheen = smoothstep(-0.58, 0.70, dot(h, across));
	float grain = (sin(left * 3200.0) + 0.62 * sin(left * 1840.0)) * (1.0 - smoothstep(0.0005, 0.0018, aa));
	vec3 metal = mix(vec3(0.092, 0.109, 0.146), vec3(0.24, 0.28, 0.337), sheen);
	metal += vec3(0.38, 0.437, 0.51) * (lobe + 0.018 * grain);
	metal += vec3(0.20, 0.134, 0.072) * max(dot(reflect(-VIEW, n), tangent), 0.0);
	float shade = smoothstep(0.0, 0.011 + aa, right);
	metal *= 0.32 + 0.68 * shade;
	metal += vec3(0.51, 0.561, 0.62) * (0.38 + lobe) * (1.0 - smoothstep(0.0004, 0.0014 + aa, left));
	metal *= 1.0 - 0.72 * smoothstep(0.106, 0.14, r);
	vec3 bevel = mix(vec3(0.41, 0.246, 0.105), vec3(1., 0.83, 0.52), sheen);
	vec3 face = mix(metal, bevel, 1.0 - smoothstep(0.0013, 0.0032 + aa, stop));
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 panel = studio_return(reflect(-VIEW, n), world, 0.51, vec3(0.0));
	face += panel * (0.074 + 0.136 * bevel);
	ALBEDO = mix(face, vec3(0.074, 0.06, 0.051) + bevel * 0.22 * lobe, wall);
}
