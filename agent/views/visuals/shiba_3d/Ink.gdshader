shader_type spatial;
render_mode unshaded, cull_front;
uniform bool foreleg = false;
uniform bool tail = false;
uniform vec3 ink : source_color = vec3(0.26,0.105,0.065);
void vertex() {
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float sun = smoothstep(-0.54, 0.88, dot(n.xy, vec2(-0.48, 0.82)));
	float width = mix(0.063, 0.034, sun);
	if (tail) {
		width *= 1.0 - smoothstep(0.56, 0.86, UV.x);
	}
	vec3 offset = n * width;
	if (foreleg) {
		offset.z -= 0.24 * smoothstep(-0.86, -0.48, VERTEX.y);
	}
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX,1.0) + vec4(offset,0.0));
}
void fragment() {
	ALBEDO = ink;
}
