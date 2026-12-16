shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

uniform vec4 lead;
uniform vec4 ride;
uniform float wide;
varying vec2 square_uv;

void vertex() {
	square_uv = UV*2.0-1.0;
	float depth = max(0.01,-(VIEW_MATRIX*vec4(lead.xyz,1.0)).z);
	float r = lead.w*1.24+depth*0.032;
	VERTEX = billboard(lead.xyz-INV_VIEW_MATRIX[2].xyz*0.18,square_uv*vec2(wide,1.0)*r,INV_VIEW_MATRIX);
}

void fragment() {
	float r = length(square_uv);
	float gain = smoothstep(0.025,0.25,ride.w)*ride.x;
	float shade = exp(-pow(1.99*r,2.45));
	ALBEDO = mix(vec3(0.017,0.044,0.094),vec3(0.064,0.021,0.012),ride.y);
	ALPHA = 0.897*gain*shade;
}
