shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/HeightField.gdshaderinc"

// One conservative upper bound per block lets rays skip empty sky and
// valleys. Round upward so linear interpolation between columns remains safe.
void fragment() {
	int row = int(UV.y / SCREEN_PIXEL_SIZE.y);
	float dz = SCREEN_PIXEL_SIZE.y / float(4*BLOCK_SIZE);
	vec4 peaks = vec4(0.0);
	for (int i=0; i<4; i++) {
		int start = (row*4+i)*BLOCK_SIZE;
		for (int j=1; j<=BLOCK_SIZE; j++) {
			float z = float(start+j)*dz;
			peaks[i] = max(peaks[i],altitude(vec2(UV.x,z)));
		}
	}
	COLOR = ceil(255.0*peaks + 0.5)/255.0;
}
