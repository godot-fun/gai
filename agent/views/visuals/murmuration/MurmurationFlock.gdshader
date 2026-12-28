shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/murmuration/MurmurationField.gdshaderinc"
#include "res://agent/views/visuals/murmuration/MurmurationSilhouette.gdshaderinc"

float bird_mask(vec2 p) {
	return silhouette(p, pose, wings, ink);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(pose.w + shutter, pose.w);
	float light = bird_mask(p);
	if (shutter > 0.018) {
		// The weights integrate to one. Slow, larger birds keep a distinct
		// silhouette while fast, subpixel birds leave a continuous stroke.
		light *= 1.0 / 10.52;
		for (int i = 1; i < 8; i++) {
			vec2 tap = vec2(float(i) * shutter * (1.0 / 7.5), 0.0);
			float weight = (1.0 - 0.08 * float(i)) / 10.52;
			light += weight * (bird_mask(p + tap) + bird_mask(p - tap));
		}
	}
	if (glint > 0.01) {
		vec2 local = p / pose.w;
		float radial = length(local);
		float spike = exp(-35.0 * min(abs(local.x), abs(local.y))) * exp(-3.2 * radial);
		float star = (0.96 * spike + 0.89 * exp(-7.4 * radial)) * max(0.0, 1.0 - radial);
		light += (1.0 - light) * glint * star;
	}
	float detail = 1.0 - smoothstep(0.054, 0.27, pose.y);
	float rim = smoothstep(0.42, 0.97, abs(p.y) / pose.x);
	float sheen = smoothstep(-0.22, 0.18, p.x);
	vec3 color = pigment.rgb * (1.0 + detail * (0.34 * sheen - 0.21));
	color = mix(color, pearl_color.rgb, detail * rim * 0.29);
	COLOR = vec4(color, pigment.a * min(1.0, light));
}
