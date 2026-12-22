shader_type spatial;
render_mode unshaded;

// Coordinates in the cage. Each ball sees two toothed races passing in
// opposite directions and a fixed circular opening in the retainer.
uniform float top_angle;
uniform float race_radius;
uniform float ball_radius;
uniform float ball_pitch;
uniform float teeth;
varying vec3 sphere;
varying vec3 axis;
varying vec3 outward;
varying vec3 tangent;
varying flat float station;

void vertex() {
	sphere = normalize(VERTEX);
	tangent = normalize(MODELVIEW_MATRIX[0].xyz);
	axis = normalize(MODELVIEW_MATRIX[1].xyz);
	outward = normalize(MODELVIEW_MATRIX[2].xyz);
	station = float(INSTANCE_ID) * ball_pitch;
}

#include "res://agent/views/visuals/black_rubiks_cube/Chromium.gdshaderinc"

void fragment() {
	vec3 p = normalize(sphere);
	vec3 n = normalize(NORMAL);
	vec3 ray = reflect(-VIEW, n);
	vec3 direction = vec3(dot(ray, tangent), dot(ray, axis), dot(ray, outward));
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float skylight;
	float key;
	vec3 color = chromium(ray, world, skylight, key);
	// Intersect the reflected ray with the shoulder of each race. A ray
	// leaving its outer edge catches the lights above the tooth instead.
	float face = sign(direction.y);
	float t = (1.12 - face * p.y) / max(0.03, abs(direction.y));
	vec3 hit = (p + t * direction) * ball_radius;
	float radius = length(hit.xz + vec2(0.0, race_radius));
	float azimuth = station + atan(hit.x, race_radius + hit.z) - face * top_angle;
	float tooth = smoothstep(-0.55, 0.45, cos(teeth * azimuth));
	float shoulder = 1.0 - smoothstep(1.388, 1.458, radius);
	float contact = smoothstep(0.59, 0.89, abs(direction.y));
	vec3 copper = vec3(0.89, 0.57, 0.298) * (0.45 + 0.54 * tooth + 0.53 * key);
	vec3 silver = vec3(0.71, 0.77, 0.85) * stripe(radius - 1.394, 0.013);
	vec3 race = copper * (0.49 + 0.48 * smoothstep(1.313, 1.361, radius)) + silver;
	float lip = stripe(direction.z + 0.245, 0.16);
	color = mix(vec3(0.048, 0.067, 0.097), color, smoothstep(-0.68, 0.05, direction.z));
	color += vec3(0.46, 0.55, 0.64) * lip * (0.38 + 0.35 * skylight);
	color = mix(color, race, shoulder * contact * (1.0 - 0.37 * skylight));
	// The two nearest balls appear in the equator of each polished
	// roller. Intersect their bounding spheres in the moving cage.
	float side = sign(direction.x);
	vec3 neighbor = vec3(side * sin(ball_pitch), 0.0, cos(ball_pitch) - 1.0) * (race_radius / ball_radius);
	vec3 separation = neighbor - p;
	float along = dot(direction, separation);
	vec3 off = direction * along - separation;
	float spot = dot(off, off);
	float lens = (1.0 - smoothstep(0.8, 1.1, spot)) * step(0.0, along);
	vec3 ghost = vec3(0.063, 0.082, 0.106) + vec3(0.61, 0.7, 0.79) * stripe(off.y - 0.26 * side, 0.275);
	color = mix(color, ghost, lens);
	// No slip at the races. Rotate the grinding marks about the radial
	// axis, keeping the specular reflection fixed in the room.
	float roll = top_angle * race_radius / ball_radius;
	float run = dot(p.xy, vec2(cos(roll + station), -sin(roll + station)));
	float polish = sin(132.0 * run) * (1.0 - smoothstep(0.012, 0.042, fwidth(run)));
	ALBEDO = color * (0.25 + 0.75 * smoothstep(0.39, 0.78, p.z)) * (1.0 + 0.027 * polish);
}
