// Use the same contact deformation for the painted surface and its outline.
uniform bool soft_pad = false;

void compress_pad(inout vec3 point, mat4 model) {
	float weight = (1.0 - smoothstep(0.57, 0.79, model[3].y)) * smoothstep(0.05, 0.22, model[1].y);
	point.xz *= 1.0 + 0.028 * weight;
	point.y += 0.044 * weight * smoothstep(0.0, 1.0, -point.y);
}
