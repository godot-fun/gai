shader_type canvas_item;
render_mode blend_add, unshaded;

// GALAXY swarm, dark theme: the additive pass that sums light over the interface.
// The body is shared with `galaxy_particle_ink.gdshader`, which compiles it under `GALAXY_INK`
// with `blend_mix` so the same composition lands on a white page as ink.
#include "res://agent/views/visuals/galaxy/galaxy_particle_body.gdshaderinc"
