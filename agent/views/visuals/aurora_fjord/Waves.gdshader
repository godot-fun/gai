shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// Store the two slope components in RG and the same waves a quarter
// cycle apart in BA. Lake rotates between them to animate the field.
// Integer wave vectors keep the slopes continuous across tile edges.
void fragment() {
	vec4 field = vec4(0.0);
	for (int i = 0; i < 80; i++) {
		float n = float(i);
		float a = 2.0*hash(vec2(n,3.4))-1.0;
		float angle = 0.77*a*(0.56+abs(a)*0.44);
		float cycles = 8.0+13.0*hash(vec2(23.0,n));
		vec2 k = round(vec2(sin(angle),cos(angle))*cycles);
		float phase = TAU*(dot(k,UV)+hash(vec2(n,51.7)));
		vec2 dir = normalize(k);
		field += vec4(dir*cos(phase),dir*sin(phase));
	}
	// Pack signed slopes into the normalized render target.
	COLOR = vec4(0.5)+0.024*field;
}
