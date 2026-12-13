// Use the same contact deformation for the painted surface and its outline.
uniform bool soft_pad = false;

void compress_pad(inout vec3 point, mat4 model) {
	float weight = (1.0 - smoothstep(0.57, 0.79, model[3].y)) * smoothstep(0.05, 0.22, model[1].y);
	float toes = smoothstep(0.12, 0.82, point.z) * (1.0 - smoothstep(0.53, 0.87, abs(point.x)));
	point.z += toes * (0.054 + 0.047 * cos(point.x * 11.0));
	point.xz *= 1.0 + 0.028 * weight;
	point.y += 0.044 * weight * smoothstep(0.0, 1.0, -point.y);
}
