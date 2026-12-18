shader_type canvas_item;
render_mode unshaded;

uniform sampler2D cloud_density : filter_linear_mipmap, repeat_enable;
uniform float elapsed;
uniform float eclipse;
uniform bool light_theme;

// A distant fixed star field, seen through a much slower camera than the
// orbital dust. Evaluate each kernel at the rendering pixel footprint.
float hash(vec2 id) {
	vec3 u = fract(id.xyx * vec3(0.1521, 0.1327, 0.1254));
	u += dot(u, u.yzx + 33.3);
	return fract((u.x + u.y) * u.z);
}

vec3 stars(vec2 q, float count, float size) {
	vec2 point = q * count;
	vec2 id = floor(point);
	float a = hash(id);
	float b = hash(id + 1.03);
	float power = a * a * a * a;
	vec2 local = (fract(point) - 0.17 - 0.66 * vec2(b, hash(id - 3.1))) / count;
	float distance = length(local) / (size * mix(0.42, 1.03, b));
	float star = exp2(-distance * distance * 1.47) + 0.128 * exp2(-distance * distance * 0.108);
	star *= 0.84 + 0.16 * sin(elapsed * 1.6 + 232.0 * b);
	vec3 tone = mix(vec3(0.29, 0.62, 1.0), vec3(0.82, 0.94, 1.0), b);
	if (a > 0.93 && b < 0.37) {
		tone = vec3(1.0, 0.73, 0.48);
	}
	return tone * star * power;
}

void fragment() {
	float distance = smoothstep(1.6, 9.8, elapsed);
	vec2 pixel = SCREEN_PIXEL_SIZE;
	vec2 film = (UV - 0.5) * vec2(pixel.y / pixel.x, 1.0);
	float bank = 0.057 * sin(elapsed * 0.38) - 0.044 * eclipse;
	vec2 q = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * film;
	vec2 p = q * (0.93 + distance * 0.14 + 0.048 * eclipse) + vec2(0.004, -0.002) * elapsed;
	vec2 band = vec2(0.96 * p.x + 0.28 * p.y, 0.96 * p.y - 0.28 * p.x);
	float cloud = textureLod(cloud_density, band * vec2(0.27, 0.49) + vec2(0.2, 0.57), 2.2).r;
	float gas = textureLod(cloud_density, band * vec2(0.82, 1.05) + vec2(0.71, 0.2), 1.0).r;
	float arm = exp2(-abs(5.2 * (band.y + 0.03 + 0.055 * cloud)));
	float nebula = (0.38 + 0.83 * cloud + 0.49 * gas) * arm;
	float footprint = max(0.00066, pixel.y * 0.71);
	vec3 lights = stars(p, 26.0, footprint * 1.38) * 0.84;
	lights += stars(p + 0.37, 60.0, footprint) * 0.59;
	lights += stars(p - 0.21, 146.0, footprint * 0.74) * (0.13 + 0.53 * nebula);
	vec3 space = vec3(0.005, 0.011, 0.026) + vec3(0.008, 0.027, 0.048) * nebula;
	vec3 sky = space + lights * (0.72 + 0.61 * arm);
	sky *= 1.0 - 0.47 * smoothstep(0.47, 1.12, length(film));
	sky *= 1.0 - 0.61 * eclipse;
	if (light_theme) {
		sky = vec3(0.95, 0.98, 1.0) - sky.zyx * 0.67;
	}
	COLOR = vec4(sky, 1.0);
}
