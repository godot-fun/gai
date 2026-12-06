shader_type canvas_item;
render_mode blend_add, unshaded;

// GALAXY foreground motes, dark theme: additive dust between the lens and the subject. The body is
// shared with `galaxy_motes_ink.gdshader`, which compiles it under `GALAXY_INK` with `blend_mix`.
#include "res://agent/views/visuals/galaxy/galaxy_motes_body.gdshaderinc"
