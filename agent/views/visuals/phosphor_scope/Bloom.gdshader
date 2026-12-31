shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D phosphor : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float radius_bias;

// Sample each halo on a rotated cross. A slightly finer mip keeps the
// glow round without losing faint, slowly fading light to quantization.
vec3 scatter(vec2 uv, vec2 pixel, float log_radius) {
	vec2 offset = exp2(log_radius)*vec2(0.63,0.31);
	vec2 a = offset*pixel;
	vec2 b = vec2(-offset.y,offset.x)*pixel;
	float lod = log_radius - 0.45;
	return 0.25*(textureLod(phosphor,uv-a,lod).rgb + textureLod(phosphor,uv+a,lod).rgb
		+ textureLod(phosphor,uv-b,lod).rgb + textureLod(phosphor,uv+b,lod).rgb);
}

// Keep the focal line sharp. Only the phosphor diffuses into the glass.
// Compress before writing to the 8-bit viewport so a hot spot can be
// distinguished from the much dimmer glow surrounding a normal trace.
void fragment() {
	vec3 line = textureLod(phosphor, SCREEN_UV, 0.0).rgb;
	vec3 core = textureLod(phosphor, SCREEN_UV, 1.5 + radius_bias).rgb;
	vec3 aura = scatter(SCREEN_UV,SCREEN_PIXEL_SIZE,2.73 + radius_bias);
	vec3 spill = scatter(SCREEN_UV,SCREEN_PIXEL_SIZE,4.19 + radius_bias);
	vec3 haze = scatter(SCREEN_UV,SCREEN_PIXEL_SIZE,5.80 + radius_bias);
	vec3 light = line + 0.52*core + 0.92*aura + 1.32*spill + 1.93*haze;
	float dither = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(0.06711056,0.00583715)))) - 0.5;
	// Preserve direct emission separately for a sharply focused center.
	COLOR = vec4(light/(1.0 + 0.57*light) + dither/255.0, dot(line,vec3(1.0)));
}
