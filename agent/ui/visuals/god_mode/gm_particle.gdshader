shader_type canvas_item;
render_mode blend_add, unshaded;

// The swarm, added as light. The body lives in `gm_swarm.gdshaderinc` and is shared with
// `gm_ink.gdshader`, which draws the same particles as subtracted ink for light backgrounds.
//
#include "res://agent/ui/visuals/god_mode/gm_swarm.gdshaderinc"
