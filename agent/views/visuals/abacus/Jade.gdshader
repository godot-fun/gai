shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

uniform vec3 tint : source_color;
uniform sampler2D layout_map : filter_nearest, repeat_disable;
uniform float phase;
varying vec3 local;
varying vec3 lens;
varying vec3 matter_normal;
varying flat vec4 bead;
varying flat float seed_value;
varying flat vec4 contact;
varying flat vec2 reflected_light;

void vertex() {
	local = VERTEX;
	bead = INSTANCE_CUSTOM;
	seed_value = fract(float(INSTANCE_ID) * 0.618034);
	mat3 axes = mat3(MODEL_MATRIX);
	float scale = length(axes[0]);
	lens = transpose(axes) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) / max(scale*scale, 0.000001) - local;
	matter_normal = NORMAL;
	int row = INSTANCE_ID % 7;
	int column = INSTANCE_ID / 7;
	vec4 p = texelFetch(layout_map, ivec2(row, column), 0);
	reflected_light = reflection_at(4.812 - p.x, 4.0 - float(column));
	int direction = row < 2 ? 1 : -1;
	vec4 high = texelFetch(layout_map, ivec2(clamp(row + direction, 0, 6), column), 0);
	vec4 low = texelFetch(layout_map, ivec2(clamp(row - direction, 0, 6), column), 0);
	// Rails and the reckoning beam are fixed stops at the ends of each deck.
	if (row == 0) { low = vec4(0.86, 1.0, 0.0, 1.0); }
	if (row == 1) { high = vec4(2.95, 1.0, 0.0, 1.0); }
	if (row == 2) { high = vec4(0.86, 1.0, 0.0, 1.0); }
	if (row == 6) { low = vec4(-2.95, 1.0, 0.0, 1.0); }
	contact.xy = exp(-max(vec2(0.0), vec2(high.x - p.x, p.x - low.x) - 0.42) * 5.7);
	contact.xy *= p.w * vec2(high.w, low.w);
	contact.zw = vec2(high.y, low.y);
}

// Trace through the oblate interior in object space. The four depths sample
// the same mineral veins from different angles as the camera moves.
vec3 mineral_layer(vec3 start, vec3 ray, float chord, float seed) {
	float cloud = 0.0;
	float vein = 0.0;
	float leaf = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 point = start + ray * ((float(i) + 0.35) * 0.25 * chord);
		vec2 q = vec2(point.x + 0.42 * point.z, point.y * 1.68 - point.x * 0.58 + point.z * 0.26);
		q = q * 6.1 + seed * 83.2;
		float mass = stone_noise(q * 0.87);
		float curl = stone_noise(q * 3.6 + mass * 3.2);
		float fibre = stone_noise(q * 12.5 + curl * 2.4);
		float density = mass * 0.54 + curl * 0.35 + fibre * 0.11;
		cloud += density * 0.25;
		vein += exp(-abs(density - 0.53) * 55.0) * smoothstep(0.32, 0.71, curl) * 0.54;
		leaf += smoothstep(0.83, 0.98, fibre) * smoothstep(0.5, 0.78, curl);
	}
	return vec3(cloud, vein, leaf);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 reflected = reflect(-VIEW, n);
	float facing = max(0.0, dot(n, VIEW));
	float rim = pow(1.0 - facing, 2.43);
	float key = max(dot(n, normalize(vec3(-0.57, 0.86, 0.31))), 0.0);
	float active = bead.x;
	float heat = bead.y;
	float heaven = bead.z;
	float fault = bead.w;
	vec3 inner = refract(-normalize(lens), normalize(matter_normal), 0.646);
	vec3 aspect = vec3(1.0, 2.18, 1.0);
	float chord = clamp(-2.0 * dot(local * aspect, inner * aspect) / max(0.001, dot(inner * aspect, inner * aspect)), 0.0, 0.87);
	vec3 cloud = mineral_layer(local, inner, chord, seed_value);
	float vein = cloud.y;
	float time = phase * 0.58 + seed_value * 8.0;
	// The brass rod seen through the two curved interfaces.
	float closest = clamp(-dot(local.xz, inner.xz) / max(0.01, dot(inner.xz,inner.xz)), 0.0, chord);
	float shaft = 1.0 - smoothstep(0.024, 0.079, length(local.xz + closest * inner.xz));
	float caustic = exp(-abs(reflected.y + 0.65 - reflected.x * 0.29) * 5.4) * (0.44 + 0.56 * facing);
	float transmission = exp(-chord * (2.53 - 0.72 * heaven));
	float scatter = clamp(0.79 * cloud.x + key * 0.20 + 0.26 * caustic + 0.26 * transmission, 0.0, 1.0);
	vec3 jade = mix(vec3(0.005, 0.395, 0.316), tint * 0.69, 0.36);
	vec3 milky = mix(vec3(0.52, 1.0, 0.85), tint, 0.19);
	vec3 dark = mix(vec3(0.005, 0.028, 0.048), jade * 0.35, heaven);
	vec3 stone = mix(dark, jade, smoothstep(0.34, 0.79, scatter));
	stone = mix(stone, milky, smoothstep(0.65 - 0.17 * heaven, 1.04, scatter + 0.09 * seed_value));
	stone += jade * (0.71 * caustic + heat * 0.63 + 0.18 * transmission);
	stone += milky * (vein * 0.28 + 0.12 * transmission);
	stone = mix(stone, vec3(0.39, 0.35, 0.087), 0.17 * shaft);
	vec3 amber = mix(vec3(0.33, 0.046, 0.003), vec3(1.0, 0.43, 0.023), scatter * 1.27);
	amber += vec3(1.0, 0.79, 0.34) * (0.86 * caustic + 0.45 * heat + 0.27 * key + 0.48 * vein + 0.18 * transmission);
	stone = mix(stone, amber, active);
	stone += vec3(1.0, 0.77, 0.31) * (cloud.z * (0.78 + 0.42 * sin(time)) + vein * 0.16);
	stone = mix(stone, vec3(0.98, 0.048, 0.014) * (0.55 + scatter), fault * 0.84);

	// Stacked beads occlude the studio lights. A neighboring amber bead
	// adds a narrow reflection on the corresponding side of the stone.
	vec2 sides = local.y > 0.0 ? contact.xz : contact.yw;
	float pole = smoothstep(0.025, 0.19, abs(local.y));
	float occlusion = pole * sides.x;
	stone *= 1.0 - 0.59 * occlusion - 0.13 * pole;
	stone += mix(milky, vec3(1.0,0.68,0.27), sides.y) * 0.15 * sides.x * exp(-abs(abs(local.y) - 0.132) * 47.0);
	stone += rim * mix(milky, vec3(1.0, 0.84, 0.39), active) * 0.79;
	vec2 pane = (reflected.xy - vec2(-0.32, 0.49)) * vec2(1.4, 5.4);
	float studio = exp(-dot(pane, pane)) * smoothstep(-0.2, 0.38, reflected.z);
	float glint = sparkle(reflected, vec3(-0.49, 0.68, 0.56), 106.0);
	float fill = sparkle(reflected, vec3(0.74, 0.43, -0.27), 16.0);
	stone += vec3(0.89, 1.0, 1.0) * (0.38 * studio + 0.90 * glint + 0.19 * fill) * (1.0 - 0.57 * occlusion);
	stone += vec3(1.0, 0.88, 0.63) * sparkle(reflected, vec3(0.93, -0.25, 0.35), 60.0);
	float seam = abs(local.y);
	float aa = max(0.001, fwidth(local.y));
	float wire = 1.0 - smoothstep(0.004, 0.004 + aa, seam);
	float ferrule = smoothstep(0.175, 0.181, seam);
	float shine = 0.91 + 0.17 * sin(phase * 1.3 + seed_value * 17.0);
	vec3 color = mix(stone, brass(n, reflected, shine) * (1.0 - 0.32 * occlusion), max(ferrule, wire * 0.87));
	color *= 1.0 - 0.78 * eclipse() * (1.0 - 0.62 * rim);
	float flash_light = 0.64 * strike_light.y + 1.23 * reflected_light.x + 0.94 * reflected_light.y;
	vec3 scatter_light = mix(vec3(0.16, 1.0, 0.813), vec3(1.0, 0.73, 0.134), active);
	color += flash_light * scatter_light * (0.24 + rim * 0.71 + 0.36 * max(n.y, 0.0));
	color += arrest() * scatter_light * (0.061 + 0.364 * rim + 0.206 * wire);
	ALBEDO = color;
}
