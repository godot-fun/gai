shader_type spatial;
render_mode unshaded, cull_back;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform vec3 tint : source_color;
uniform float phase;
varying vec3 local;
varying vec4 bead;
varying float seed_value;

void vertex() {
	local = VERTEX;
	bead = INSTANCE_CUSTOM;
	seed_value = fract(float(INSTANCE_ID) * 0.618034);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	float facing = max(0.0, dot(n, VIEW));
	float rim = pow(1.0 - facing, 2.25);
	float key = max(dot(n, normalize(vec3(-0.57, 0.86, 0.31))), 0.0);
	float light = bead.x;
	float heat = bead.y;
	float heaven = bead.z;
	float fault = bead.w;

	// Mineral clouds follow the body as it slides. A vein of gold dust sits
	// under the polished skin, behind the reflected window and the rim.
	vec2 p = vec2(local.x + local.z * 0.45, local.y * 1.9 - local.x * 0.44);
	p = p * 5.0 + 57.0 * seed_value;
	float cloudy = stone_noise(p);
	float grain = stone_noise(p * 3.6 + cloudy * 3.3);
	float mineral = cloudy * 0.64 + grain * 0.27 + stone_noise(p * 11.0) * 0.09;
	float filament = exp(-abs(mineral - 0.53) * 72.0) * smoothstep(0.5, 0.78, grain);
	float depth = smoothstep(0.0, 0.95, facing);
	float caustic = exp(-abs(r.y + 0.67 - r.x * 0.29) * 4.2) * (0.42 + 0.58 * depth);
	float scatter = clamp(0.54 * mineral + key * 0.29 + 0.25 * caustic + 0.22 * (1.0 - depth), 0.0, 1.0);
	vec3 jade = mix(vec3(0.0, 0.36, 0.32), tint * 0.66, 0.37);
	vec3 milky = mix(vec3(0.49, 1.0, 0.85), tint, 0.18);
	vec3 dark = mix(vec3(0.006, 0.031, 0.052), jade * 0.52, heaven);
	vec3 stone = mix(dark, jade, smoothstep(0.20, 0.72, scatter));
	stone = mix(stone, milky, smoothstep(0.54 - 0.17 * heaven, 1.0, scatter + 0.10 * seed_value));
	stone += jade * (0.75 * caustic + heat * 0.65);
	stone += vec3(1.0, 0.81, 0.43) * filament * 0.42;

	vec3 amber = mix(vec3(0.43, 0.085, 0.012), vec3(1.0, 0.46, 0.045), scatter * 1.22);
	amber += vec3(1.0, 0.84, 0.34) * (0.84 * caustic + 0.38 * heat + 0.24 * key + 0.3 * filament);
	stone = mix(stone, amber, light);
	stone = mix(stone, vec3(0.99, 0.082, 0.036) * (0.5 + scatter), fault);
	float shadow = smoothstep(0.06, 0.18, abs(local.y));
	stone *= 1.0 - shadow * 0.47;
	stone += rim * mix(milky, vec3(1.0, 0.84, 0.39), light) * 0.87;
	vec2 pane = (r.xy - vec2(-0.32, 0.49)) * vec2(1.4, 5.4);
	float studio = exp(-dot(pane, pane)) * smoothstep(-0.2, 0.38, r.z);
	float glint = sparkle(r, vec3(-0.49, 0.68, 0.56), 80.0);
	float fill = sparkle(r, vec3(0.74, 0.43, -0.27), 16.0);
	stone += vec3(0.89, 1.0, 1.0) * (0.38 * studio + 0.82 * glint + 0.19 * fill);
	stone += vec3(1.0, 0.88, 0.63) * sparkle(r, vec3(0.93, -0.25, 0.35), 60.0);
	float seam = abs(local.y);
	float aa = max(0.001, fwidth(local.y));
	float wire = 1.0 - smoothstep(0.005, 0.005 + aa, seam);
	float ferrule = smoothstep(0.175, 0.181, seam);
	float shine = 0.91 + 0.17 * sin(phase * 1.3 + seed_value * 17.0);
	ALBEDO = mix(stone, brass(n, r, shine), max(ferrule, wire * 0.77));
}
