shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 shutter;
uniform float intensity;
varying vec2 along;
varying float trail;
varying float brightness;
varying vec3 hue;

// Wrap the eye's neighbourhood, not the camera axes. Each speck keeps its
// world position until it has completely faded at the far edge of the box.
void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	float span = key.w < 0.76 ? 7.0 : 17.0;
	vec3 delta = (fract(key.xyz - CAMERA_POSITION_WORLD / span + 0.5) - 0.5) * span;
	vec3 eye = mat3(VIEW_MATRIX) * delta;
	vec3 previous = eye + mat3(VIEW_MATRIX) * shutter;
	float range = length(eye) / span;
	float fade = smoothstep(0.023, 0.094, range) * (1.0 - smoothstep(0.28, 0.49, range));
	fade *= smoothstep(0.10, 0.32, -eye.z);
	vec4 clip = PROJECTION_MATRIX * vec4(eye, 1.0);
	vec4 before = PROJECTION_MATRIX * vec4(previous, 1.0);
	vec2 drift = (before.xy / max(before.w, 0.1) - clip.xy / max(clip.w, 0.1)) * VIEWPORT_SIZE * 0.5;
	float speed = length(drift);
	vec2 axis = speed > 0.001 ? drift / speed : vec2(0.0, 1.0);
	float size = (0.46 + 0.58 * key.x + 0.46 * (1.0 - range * 2.0)) * max(0.81, VIEWPORT_SIZE.y / 1152.0);
	trail = min(speed * 0.5, VIEWPORT_SIZE.y * 0.013) / size;
	along = VERTEX.xy * vec2(2.4 + trail, 2.4);
	vec2 offset = mat2(axis, vec2(-axis.y, axis.x)) * along * size;
	clip.xy += offset * 2.0 * clip.w / VIEWPORT_SIZE;
	POSITION = clip;
	brightness = fade * intensity * (0.18 + 0.55 * key.y * key.y) * inversesqrt(1.0 + 0.28 * trail);
	hue = mix(vec3(0.43, 0.65, 0.96), vec3(1.0, 0.81, 0.53), key.z * key.z);
}

void fragment() {
	vec2 d = vec2(max(abs(along.x) - trail, 0.0), along.y);
	float falloff = exp(-dot(d, d)) * (1.0 - 0.4 * abs(along.x) / (trail + 2.4));
	ALBEDO = hue;
	ALPHA = brightness * falloff;
}
