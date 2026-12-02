shader_type canvas_item;
render_mode unshaded, blend_mix;

// Top half of "Sob a Lua": shows the painted sky buffer (sky, moon, stars, hills and the figure
// with the parasol) exactly as the SubViewport rendered it, then darkens it with the source's
// radial vignette. The water below samples the same buffer through MoonlightOnWaterSurface.gdshader.

uniform sampler2D sky_texture : filter_linear, repeat_disable;
// Full effect size in the source's 800-space pixels.
uniform vec2 full_size = vec2(800.0, 800.0);
// This rect inside the full effect, in UV units.
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform vec2 uv_scale = vec2(1.0, 0.66);
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	vec3 color = texture(sky_texture, UV).rgb;
	vec2 full_pixel = (uv_offset + UV * uv_scale) * full_size;
	float vignette_distance = length(full_pixel - vec2(full_size.x * 0.5, full_size.y * 0.47));
	float vignette = smoothstep(full_size.y * 0.3, full_size.y * 0.75, vignette_distance) * 0.5;
	COLOR = vec4(color * (1.0 - vignette), overlay_opacity);
}
