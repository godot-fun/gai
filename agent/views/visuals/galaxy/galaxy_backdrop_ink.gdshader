shader_type canvas_item;
render_mode blend_mix, unshaded;

// GALAXY deep space, light theme: same body, but the dust band is dropped and the far stars are
// spent as faint ink instead of added light.
#define GALAXY_INK
#include "res://agent/views/visuals/galaxy/galaxy_backdrop_body.gdshaderinc"
