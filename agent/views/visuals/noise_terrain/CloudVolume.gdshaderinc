uniform sampler2D cloud_field : filter_linear, repeat_disable;

// Interleaved gradient noise stays fixed on the pixel so the fine
// edges of both volumes do not sparkle as the wind moves through them.
float cloud_jitter(vec2 pixel) {
	return fract(52.982*fract(dot(pixel,vec2(0.06711056,0.00583715))));
}

vec2 tile(float slice) {
	return vec2(mod(slice,8.0),floor(mod(slice,64.0)/8.0));
}

// Trilinear sampling of the wrapped atlas. Red gives the cloud body, green
// is used as higher-frequency erosion and blue controls the windward crests.
vec3 field(vec3 p) {
	vec2 uv = (1.0+fract(p.xy)*126.0)/128.0;
	float z = p.z*64.0;
	float k = floor(z);
	vec3 lo = textureLod(cloud_field,(tile(k)+uv)/8.0,0.0).rgb;
	vec3 hi = textureLod(cloud_field,(tile(k+1.0)+uv)/8.0,0.0).rgb;
	return mix(lo,hi,fract(z));
}
