#include "jarvis_field.gdshaderinc"

// Analytic studio reflections keep the metal readable without an environment
// texture. Three broad panels are separated by dark gaps and narrow strip lights.
vec3 studio(vec3 r, float roughness) {
	float bevel = 0.023 + roughness * 0.21;
	float a = dot(r, normalize(vec3(0.42, 0.88, -0.27)));
	float b = dot(r, normalize(vec3(0.88, -0.43, 0.21)));
	float panel = smoothstep(0.21 - bevel, 0.21 + bevel, a);
	panel *= 1.0 - smoothstep(0.61 - bevel, 0.61 + bevel, a);
	float top = smoothstep(0.71, 0.99, a);
	float window = bell((a - 0.64) / (0.042 + bevel)) * smoothstep(-0.18, 0.54, -b);
	float edge = bell((b + 0.81) / (0.038 + bevel));
	float strip = bell((a + 0.70) / (0.024 + bevel)) * smoothstep(-0.36, 0.56, b);
	float floor_light = bell((a + 0.88) / 0.14);
	vec3 light = vec3(0.18, 0.45, 0.88) * (0.34 * panel + 0.27 * floor_light);
	light += ICE * (0.71 * top + 0.89 * strip + 0.34 * edge);
	light += vec3(1.0, 0.94, 0.87) * (1.29 * window + 0.14 * panel);
	return light * (1.0 - roughness * 0.47);
}

vec3 metal(vec3 n, vec3 view, vec3 position, float roughness, float brass) {
	vec3 r = reflect(-view, n);
	float facing = saturate(dot(n, view));
	float rim = sq(1.0 - facing);
	vec3 to_core = -safe_unit(position);
	float key = saturate(0.34 + 0.66 * dot(n, normalize(vec3(-0.45, 0.76, 0.47))));
	float glow = saturate(dot(n, to_core));
	float core_image = pow(saturate(dot(to_core, r)), 7.0 + 21.0 * (1.0 - roughness));
	vec3 base = mix(vec3(0.068, 0.123, 0.219), vec3(0.52, 0.255, 0.072), brass);
	vec3 chrome = mix(vec3(0.71, 0.87, 1.0), vec3(1.38, 0.78, 0.32), brass);
	vec3 lit = NIGHT * 0.62 + base * (0.13 + 0.65 * key);
	lit += chrome * studio(r, roughness) * (0.53 + 0.50 * rim);
	lit += mix(primary.rgb, ICE, 0.46) * (0.14 * glow + 0.87 * core_image);
	lit += (primary.rgb * 0.34 + ICE * 0.26) * rim;
	return lit;
}
