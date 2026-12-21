shader_type spatial;

uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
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
	} else {
		float broad = texture(noise_texture, UV + vec2(drift, 0.0)).r;
		float detail = texture(noise_texture, UV * vec2(3.0, 4.0) + vec2(drift * 2.0, broad * 0.15)).r;
		density = broad + detail;
	}
	float incidence = dot(normalize(NORMAL), normalize(VIEW_MATRIX[3].xyz - VERTEX));
	float illumination = smoothstep(-0.28, 0.75, incidence);
	if (occluder_count > 0) {
		illumination *= stellar_visibility((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, incidence);
	}
	ALBEDO = brightness * mix(vec3(0.20, 0.32, 0.55), vec3(2.1, 2.0, 1.9), illumination);
	ALPHA = 0.68 * smoothstep(threshold - fluffiness, threshold + fluffiness, density);
}
