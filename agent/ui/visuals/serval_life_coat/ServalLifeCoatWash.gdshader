shader_type canvas_item;
render_mode blend_mix, unshaded;

// Pointer wash of the Serval "LifeCoat": the site's 550 px disc with a closest-side radial
// gradient (30% #703fdc, screen-blended in dark mode) that eases in while the pointer is over the
// coat. Mixing at that same 30% alpha is what a screen blend of a dark-mode overlay works out to,
// and in light mode the source multiplies a 30% #ded3ff disc, which is the same mix over white.
// The coat's own intersected edge masks feather the disc too, because the source clips the wash
// inside the masked coat box.

uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform vec2 center = vec2(0.5, 0.5);
uniform float radius = 0.19;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 feather = vec2(0.14, 0.11);
uniform vec4 wash_color : source_color = vec4(0.439, 0.247, 0.863, 0.3);

void fragment() {
	float aspect = resolution.x / max(resolution.y, 1.0);
	float distance_to_center = length((UV - center) * vec2(aspect, 1.0)) / max(radius, 0.0001);
	float disc = 1.0 - smoothstep(0.0, 1.0, distance_to_center);
	disc *= disc;
	float mask = smoothstep(0.0, max(feather.x, 0.001), UV.x) * smoothstep(0.0, max(feather.x, 0.001), 1.0 - UV.x)
		* smoothstep(0.0, max(feather.y, 0.001), UV.y) * smoothstep(0.0, max(feather.y, 0.001), 1.0 - UV.y);
	COLOR = vec4(wash_color.rgb, clamp(disc * mask * strength * wash_color.a, 0.0, 1.0));
}
