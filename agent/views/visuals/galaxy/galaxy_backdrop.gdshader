shader_type canvas_item;
render_mode blend_add, unshaded;

// GALAXY deep space, dark theme: the additive sky. The body is shared with
// `galaxy_backdrop_ink.gdshader`, which compiles it under `GALAXY_INK` with `blend_mix`.
#include "res://agent/views/visuals/galaxy/galaxy_backdrop_body.gdshaderinc"
