shader_type canvas_item;
render_mode blend_mix, unshaded;

// GALAXY swarm, light theme. Additive light adds nothing to white chat, so the ink variant spends
// the summed brightness as alpha over the dark palette in `galaxy_common.gdshaderinc`.
#define GALAXY_INK
#include "res://agent/views/visuals/galaxy/galaxy_particle_body.gdshaderinc"
