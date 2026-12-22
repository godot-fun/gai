shader_type spatial;
render_mode unshaded;

// Coordinates in the cage. Each ball sees two toothed races passing in
// opposite directions and a fixed circular opening in the retainer.
uniform float top_angle;
uniform float race_radius;
uniform float ball_radius;
uniform float ball_pitch;
uniform float teeth;
uniform float face_clearance;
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
	float slope = max(0.025, abs(direction.y));
	float t = (face_clearance - face * p.y * ball_radius) / slope;
	vec3 hit = p * ball_radius + t * direction;
	float radius = length(hit.xz + vec2(0.0, race_radius));
	float azimuth = station + atan(hit.x, race_radius + hit.z) - face * top_angle;
	float softness = smoothstep(0.035, 0.28, length(fwidth(ray)));
	float width = 0.003 + 0.019 * softness + t * 0.038;
	float shoulder = (1.0 - smoothstep(1.358 - width, 1.358 + width, radius))
		* smoothstep(1.19 - width, 1.19 + width, radius);
	float contact = 1.0 - smoothstep(0.133, 0.388, t);
	vec3 copper = vec3(0.89, 0.57, 0.298);
	vec3 silver = vec3(0.71, 0.81, 0.948);
	float channel = stripe(radius - race_radius, 0.025 + width);
	float lip_glint = stripe(radius - 1.349, 0.008 + width);
	// Beyond the narrow running surface, the ray falls on the shoulder
	// of the gear. Stations see different teeth as each deck advances.
	vec3 flank = hit + direction * (0.018 / slope);
	float phase = (station + atan(flank.x, race_radius + flank.z) - face * top_angle) * teeth;
	float tooth = mix(smoothstep(-0.51, 0.423, cos(phase)), 0.5, softness);
	float flank_radius = length(flank.xz + vec2(0.0, race_radius));
	float land = smoothstep(1.294, 1.337, flank_radius)
		* (1.0 - smoothstep(1.352 - width, 1.36 + width, flank_radius));
	float tooth_edge = stripe(cos(phase) - 0.36, 0.31) * (1.0 - softness);
	float crown = (0.29 + 0.52 * skylight) * (1.0 - 0.56 * channel) + 0.38 * lip_glint;
	vec3 race = silver * crown + copper * (0.16 + 0.31 * tooth) * channel;
	vec3 flutes = copper * (0.12 + 0.77 * tooth + 0.28 * key) + 0.32 * tooth_edge;
	race = mix(race, flutes, land);
	float lip = stripe(direction.z + 0.245, 0.16);
	color = mix(vec3(0.048, 0.067, 0.097), color, smoothstep(-0.68, 0.05, direction.z));
	color += vec3(0.46, 0.55, 0.64) * lip * (0.38 + 0.35 * skylight);
	color = mix(color, race, contact * (0.84 * shoulder + 0.12 * land));
	// Past the edge of the race only the strip of bronze at the
	// window can return light. Resolve it against the curved rim.
	float rim_depth = (0.058 - p.z * ball_radius) / max(direction.z, 0.01);
	vec2 window = p.xy * ball_radius + rim_depth * direction.xy;
	float window_band = stripe(length(window) - 0.082, 0.011 + 0.006 * softness);
	float aperture = window_band * (1.0 - smoothstep(0.008, 0.046, abs(rim_depth)));
	color = mix(color, copper * (0.48 + 0.46 * skylight), 0.76 * aperture);
	// The two nearest balls appear in the equator of each polished
	// roller. Intersect their bounding spheres in the moving cage.
	float side = sign(direction.x);
	vec3 neighbor = vec3(side * sin(ball_pitch), 0.0, cos(ball_pitch) - 1.0) * (race_radius / ball_radius);
	vec3 separation = neighbor - p;
	float along = dot(direction, separation);
	vec3 off = direction * along - separation;
	float spot = dot(off, off);
	float lens = (1.0 - smoothstep(0.8, 1.1, spot)) * step(0.0, along);
	vec3 neighbor_n = normalize(off - direction * sqrt(max(0.0001, 1.0 - spot)));
	vec3 secondary = reflect(direction, neighbor_n);
	float arc = stripe(secondary.z + secondary.x * 0.46 - 0.24, 0.22);
	vec3 ghost = vec3(0.046, 0.063, 0.084) + silver * arc * 0.78;
	ghost += copper * 0.53 * stripe(secondary.y - 0.87 * side, 0.17);
	color = mix(color, ghost, lens);
	// No slip at the races. Rotate the grinding marks about the radial
	// axis, keeping the specular reflection fixed in the room.
	float roll = top_angle * race_radius / ball_radius;
	float run = dot(p.xy, vec2(cos(roll + station), -sin(roll + station)));
	float polish = sin(132.0 * run) * (1.0 - smoothstep(0.012, 0.042, fwidth(run)));
	ALBEDO = color * (0.25 + 0.75 * smoothstep(0.39, 0.78, p.z)) * (1.0 + 0.027 * polish);
}
