#version 450

// Match the divisor in YUVGPUConverter::_convert_internal.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

// Sets 0 through 3 hold the input planes. Set 4 is the playback surface.
layout(r8, set = 0, binding = 0) uniform restrict readonly image2D tex_y;
layout(r8, set = 1, binding = 0) uniform restrict readonly image2D tex_u;
layout(r8, set = 2, binding = 0) uniform restrict readonly image2D tex_v;
layout(r8, set = 3, binding = 0) uniform restrict readonly image2D tex_a;
layout(rgba8, set = 4, binding = 0) uniform restrict writeonly image2D output_image;

// Match YUVGPUConverter::PushConstant. The host sends one four-byte alpha flag.
layout(push_constant, std430) uniform Params {
	bool use_alpha;
}
params;

// Convert one output pixel per invocation.
void main() {
	ivec2 uv = ivec2(gl_GlobalInvocationID.xy);
	// The host rounds dispatch dimensions up to whole 8x8 groups.
	if (any(greaterThanEqual(uv, imageSize(output_image)))) {
		return;
	}
	// Each 4:2:0 chroma sample covers a 2x2 luma block. Alpha uses full resolution.
	ivec2 uv_chroma = uv / 2;

	float y = imageLoad(tex_y, uv).r;
	vec2 chroma;
	chroma.r = imageLoad(tex_u, uv_chroma).r;
	chroma.g = imageLoad(tex_v, uv_chroma).r;
	float u = chroma.r - 0.5;
	float v = chroma.g - 0.5;
	vec4 rgba;
	rgba.r = y + (1.403 * v);
	rgba.g = y - (0.344 * u) - (0.714 * v);
	rgba.b = y + (1.770 * u);
	if (params.use_alpha) {
		rgba.a = imageLoad(tex_a, uv).r;
	} else {
		rgba.a = 1.0;
	}
	imageStore(output_image, uv, rgba);
}
