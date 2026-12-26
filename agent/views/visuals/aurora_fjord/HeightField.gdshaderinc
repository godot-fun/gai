// The projection and the range table must sample the same depth slices.
// Each channel covers one block. Rows hold four consecutive blocks.
uniform sampler2D elevation : repeat_disable, filter_linear;
const int BLOCK_SIZE = 8;

float altitude(vec2 p) {
	return dot(textureLod(elevation,p,0.0).rg,vec2(1.0,1.0/255.0));
}
