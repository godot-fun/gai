shader_type spatial;

uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform sampler2D convection : repeat_enable, filter_linear_mipmap;
uniform float skim;
uniform bool geographic = false;
uniform float drift = 0.0;
uniform float brightness : hint_range(0.0, 2.0) = 0.5;
uniform float threshold : hint_range(0.0, 2.0) = 1.2;
uniform float fluffiness : hint_range(0.0, 2.0) = 0.1;

render_mode unshaded;
#include "res://agent/views/visuals/solar_system/shaders/eclipse.gdshaderinc"
#include "res://agent/views/visuals/solar_system/shaders/geography.gdshaderinc"
varying vec3 local;

void vertex() {
	local = VERTEX;
	if (geographic) {
		VERTEX *= CLOUD_RADIUS;
	}
}

void fragment() {
	float density;
	if (geographic) {
		vec3 p = normalize(local);
		density = weather_density(noise_texture, p, drift, earth_lod(p));
		if (skim > 0.0) {
			vec2 uv = earth_coordinates(p) + vec2(drift, 0.0);
			float curd = texture(convection, uv * vec2(58.0, 29.0)).r;
			float silk = texture(convection, uv * vec2(119.0, 75.0) + curd * 0.27).r;
			float cumulus = 0.54 * curd + 0.48 * silk;
			density += skim * (cumulus - 0.38) * (0.6 + density);
		}
	} else {
		// Thin high clouds follow the tilted parallels of Uranus. Use the local
		// normal for latitude so the bands remain smooth over both poles.
		vec3 p = normalize(local);
		float broad = texture(noise_texture, vec2(p.x * 0.36 + drift, p.y * 2.1 + 0.14 * p.z)).r;
		float detail = texture(noise_texture, vec2(p.z * 0.41 - drift, p.y * 6.3 + 0.18 * broad)).r;
		density = 0.84 * broad + 0.68 * detail + 0.14 * sin(p.y * 36.0 + 2.5 * broad);
	}
	float incidence = dot(normalize(NORMAL), normalize(VIEW_MATRIX[3].xyz - VERTEX));
	float illumination = smoothstep(-0.28, 0.75, incidence);
	if (occluder_count > 0) {
		illumination *= stellar_visibility((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, incidence);
	}
	ALBEDO = brightness * mix(vec3(0.20, 0.32, 0.55), vec3(2.1, 2.0, 1.9), illumination);
	if (geographic && skim > 0.0) {
		float dawn = pow(max(0.0, dot(-VIEW, normalize(VIEW_MATRIX[3].xyz - VERTEX))), 12.0);
		ALBEDO += vec3(0.96, 0.34, 0.10) * dawn * smoothstep(-0.25, 0.06, incidence) * skim;
	}
	ALPHA = 0.68 * smoothstep(threshold - fluffiness, threshold + fluffiness, density);
}
