shader_type canvas_item;
render_mode unshaded;

uniform bool night;
uniform float rain;
uniform float clock;
uniform vec2 grid;
uniform vec2 light_cell;

float dust(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 cell = floor(SCREEN_UV * grid);
	vec2 uv = (cell + 0.5) / grid;
	float y = uv.y;
	float grain = dust(cell);
	float warm = exp(-pow(abs(uv.x - 0.53) * 2.7, 2.0));
	float haze = smoothstep(0.04, 0.53, y);
	vec3 sky;
	vec2 from_light = (cell - light_cell) / grid.y;
	if (night) {
		sky = mix(vec3(0.043, 0.054, 0.188), vec3(0.128, 0.218, 0.48), smoothstep(-0.075, 0.23, y));
		sky = mix(sky, vec3(0.410, 0.323, 0.663), smoothstep(0.145, 0.353, y));
		sky = mix(sky, vec3(1.0, 0.46, 0.555), smoothstep(0.294, 0.483, y));
		sky = mix(sky, vec3(1.0, 0.73, 0.49), smoothstep(0.446, 0.57, y));
		sky += vec3(0.105, 0.074, 0.046) * warm * haze;
		float band = abs(uv.x + uv.y * 1.8 - 0.51 + 0.025 * sin(uv.y * 24.0 + clock * 0.025));
		sky += vec3(0.038, 0.041, 0.079) * exp(-band * band * 42.0) * (0.48 + grain * 0.72);
	} else {
		sky = mix(vec3(0.125, 0.539, 0.844), vec3(0.445, 0.81, 0.951), smoothstep(-0.09, 0.265, y));
		sky = mix(sky, vec3(0.991, 0.91, 0.726), smoothstep(0.184, 0.483, y));
		sky = mix(sky, vec3(1.0, 0.737, 0.557), smoothstep(0.42, 0.57, y));
		sky += vec3(0.075, 0.027, 0.007) * warm * haze;
		// Bands of sunlight spread out from one point, slowly separating as
		// they approach the horizon. Keep the angular edges on the same grid.
		float slope = from_light.x / max(0.025, from_light.y + 0.02);
		float band = abs(slope + 0.70 + 0.05 * sin(0.14 * clock));
		float rays = 0.84 * (1.0 - smoothstep(0.08, 0.15, band));
		rays += 0.49 * (1.0 - smoothstep(0.021, 0.052, abs(band - 0.268)));
		rays *= smoothstep(0.011, 0.055, from_light.y) * (1. - smoothstep(0.1, 0.39, from_light.y));
		sky = mix(sky, vec3(1.0, 0.987, 0.874), rays * 0.27 * (1.0 - rain));
	}
	sky *= 1.0 - 0.11 * (1.0 - warm) * (0.65 + haze);
	sky = mix(sky, night ? vec3(0.115, 0.15, 0.33) : vec3(0.55, 0.68, 0.81), rain * 0.72);
	sky += (grain - 0.5) * 0.009;
	COLOR = vec4(sky, 1.0);
}
