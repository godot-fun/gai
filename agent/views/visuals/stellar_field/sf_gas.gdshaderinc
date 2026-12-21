// Hardware-filtered, periodically tiled noise shared by the clouds and photosphere.
uniform sampler3D noise_cube : filter_linear, repeat_enable;

float sf_cloud_noise(vec3 p) {
	return textureLod(noise_cube, p / 48.0, 0.0).r;
}

// Low-frequency displacement, followed by ridges and a finer broken surface.
// The texture is periodic in all directions, so the camera can fly around it.
vec3 sf_turbulence(vec3 p) {
	vec3 curl = vec3(sf_cloud_noise(p), sf_cloud_noise(p + 13.6), sf_cloud_noise(p - 8.3));
	vec3 q = p * 2.06 + 1.76 * (curl - 0.5);
	float cloud = 0.43 * curl.x + 0.30 * sf_cloud_noise(q);
	q = q.zxy * 2.13 + curl * 2.85;
	float vein = sf_cloud_noise(q);
	float grit = sf_cloud_noise(q.zxy * 2.31 + vein * 1.37);
	return vec3(cloud + 0.18 * vein + 0.09 * grit, vein, grit);
}
