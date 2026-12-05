shader_type canvas_item;
render_mode blend_sub, unshaded;

// The same swarm, subtracted: the twin of `ep_particle.gdshader` for light backgrounds.
// On a dark page the subtraction clamps to black and nothing shows; on a white page the
// additive pass is invisible and this one carries the whole picture. Neither pass asks the
// theme which one is on screen.
//
#include "res://agent/ui/visuals/ephemeris/ep_swarm.gdshaderinc"
