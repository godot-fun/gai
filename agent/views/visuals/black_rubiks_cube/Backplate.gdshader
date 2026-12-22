shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D train : filter_linear, repeat_disable;
uniform float exposed = 0.0;
uniform float span;
uniform float quarter;
varying vec2 mirror_uv;
varying float height;

void vertex() {
	// The four plates are cut from the same blank, rotated in quarter
	// turns. Their raised borders meet along the two centre lines.
	float a = PI * 0.5 * float(INSTANCE_ID);
	vec2 x = vec2(cos(a), sin(a));
	vec2 p = mat2(x, vec2(-x.y, x.x)) * (VERTEX.xy + vec2(quarter));
	mirror_uv = vec2(0.5) - p / span;
	height = VERTEX.z;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 ray = reflect(-VIEW, n);
	float grazing = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	float bank = smoothstep(-0.96, 0.52, ray.y - ray.x * 0.32);
	float rim = 1.0 - smoothstep(0.035, 0.22, abs(ray.x + 0.52 * ray.y - 0.35));
	vec3 c = COLOR.rgb * (0.37 + 0.4 * bank + 0.34 * rim);
	if (exposed > 0.0 && height > 0.028 && height < 0.029) {
		vec2 pixel = vec2(1.18) / vec2(textureSize(train, 0));
		// A slight satin haze softens the second image, leaving the
		// actual tooth crests as the sharpest part of the mechanism.
		vec3 image = textureLod(train, mirror_uv, 0.0).rgb * 0.36;
		image += textureLod(train, mirror_uv + pixel, 0.0).rgb * 0.16;
		image += textureLod(train, mirror_uv - pixel, 0.0).rgb * 0.16;
		pixel.x = -pixel.x;
		image += textureLod(train, mirror_uv + pixel, 0.0).rgb * 0.16;
		image += textureLod(train, mirror_uv - pixel, 0.0).rgb * 0.16;
		vec3 bed = vec3(0.071, 0.084, 0.101) * (0.81 + 0.42 * bank + 0.19 * rim);
		vec3 reflected = image * vec3(0.89, 0.91, 0.946) * (0.252 + 0.24 * grazing);
		c = mix(c, bed + reflected, exposed);
	}
	ALBEDO = c;
}
