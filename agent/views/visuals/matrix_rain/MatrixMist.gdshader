shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixMist.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform bool light_mode;
uniform float strength;

void fragment() {
	vec2 at = UV * weather.xy;
	vec3 cloud = cloud_field(at);
	if (cloud.x < 0.025) { discard; }
	// Fine, broken silver linings. The underlying interface stays completely dry
	// in the open sky and between the wisps.
	float rim = 1.0 - smoothstep(0.03, 0.29, abs(cloud.x - 0.71));
	float lit = smoothstep(0.48, 0.84, cloud.y);
	vec2 d = (at - wind.xy) / max(wind.z, 1.0);
	float light = exp2(-dot(d, d) * 0.77) * wind.w;
	vec3 color = light_mode ? vec3(0.15, 0.37, 0.47) : vec3(0.46, 0.74, 0.79);
	color = mix(color, light_mode ? vec3(0.01, 0.49, 0.42) : vec3(0.22, 0.95, 0.74), light * 0.72);
	float alpha = cloud.x * (0.066 + lit * 0.083 + light * 0.07) + rim * lit * 0.033;
	if (cloud.z > 0.0) {
		vec2 q = (at - cloud_bank.xy) * weather.w / vec2(154.0, 103.0);
		float inner = cloud_bank.w * exp2(-1.5 * dot(q, q)) * cloud.z;
		float lining = smoothstep(0.14, 0.56, cloud.z) * (1.0 - smoothstep(0.56, 0.94, cloud.z));
		float soft_light = smoothstep(0.28, 0.73, cloud.y - 0.045 * q.y);
		vec3 shade = light_mode ? vec3(0.14, 0.35, 0.39) : vec3(0.18, 0.38, 0.47);
		vec3 silver = light_mode ? vec3(0.12, 0.46, 0.56) : vec3(0.58, 0.85, 0.86);
		color = mix(color, mix(shade, silver, 0.17 * lining + 0.83 * soft_light), cloud.z);
		color = mix(color, light_mode ? vec3(0.04, 0.45, 0.38) : vec3(0.43, 0.94, 0.78), inner);
		alpha += cloud.z * (0.08 + 0.21 * soft_light) + lining * lit * 0.042 + inner * 0.09;
	}
	COLOR = vec4(color, alpha * strength * COLOR.a * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
