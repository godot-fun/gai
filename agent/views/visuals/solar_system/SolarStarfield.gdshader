shader_type canvas_item;
render_mode unshaded;

uniform sampler2D dust : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_coverage : filter_linear, repeat_disable;
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform vec2 camera_drift = vec2(0.0);
uniform vec3 layer_offsets = vec3(0.0);
uniform vec4 effect_state = vec4(0.0, 0.18, 0.0, 0.0); // activity, color, failure, elapsed
uniform vec4 accent_color : source_color = vec4(0.38, 0.72, 1.0, 1.0);
uniform vec4 base_color : source_color = vec4(0.88, 0.92, 0.96, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform vec4 success_color : source_color;
uniform float result_pulse;
uniform vec4 framing; // projected centre, radius in screen heights, lens pull
uniform vec4 illumination; // image-space sunlight, phase cosine, Earth
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform float presentation_strength : hint_range(0.0, 1.0) = 1.0;


// Integer cell identity stays stable while the slow drift moves stars across pixel boundaries.
vec3 random_cell(vec2 cell) {
	vec3 q = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

vec4 stars(vec2 pixel, float offset, float scale, float density, float size) {
	vec2 grid = pixel / scale + vec2(offset, 0.0);
	vec3 seed = random_cell(mod(floor(grid), 4096.0) + scale);
	vec4 result = vec4(0.0);
	if (seed.z < density) {
		vec2 d = (fract(grid) - mix(vec2(0.19), vec2(0.81), seed.xy)) * scale;
		float magnitude = 1.0 - seed.z / density;
		float visibility = smoothstep(0.0, 0.19, magnitude);
		float radius = max(0.51, size * (0.52 + magnitude * 0.65));
		float r2 = dot(d, d) / (radius * radius);
		float core = exp(-r2) + 0.14 * exp(-r2 * 0.093);
		if (size > 0.95 && magnitude > 0.74) {
			core += 0.56 * exp(-min(abs(d.x), abs(d.y)) * 2.7 - length(d) * 0.37);
		}
		float flicker = 0.85 + 0.15 * sin(effect_state.w * (1.0 + seed.x * 1.7) + seed.y * TAU);
		vec3 tint = mix(vec3(0.54, 0.74, 1.0), vec3(1.0, 0.88, 0.7), seed.x * seed.x);
		tint = mix(tint, base_color.rgb, 0.22 + 0.6 * light_mode);
		tint = mix(tint, accent_color.rgb, effect_state.y * seed.y * 0.38);
		tint = mix(tint, error_color.rgb, effect_state.z * 0.62);
		result = vec4(tint, core * visibility * flicker * (0.38 + magnitude) * (0.85 + effect_state.x * 0.32));
	}
	return result;
}

void fragment() {
	float focus = framing.w;
	vec2 pixel = (UV - 0.5) * resolution * (1.0 - focus * 0.14) + 0.5 * resolution;
	vec2 p = (pixel - resolution * 0.5) / resolution.y;
	p += camera_drift * (0.34 / resolution.y);
	vec2 uv = vec2(p.x, p.y + 0.38 * p.x + 0.09) * vec2(0.52, 1.15);
	float warp = texture(dust, uv * 1.3 + 0.36).r;
	float clouds = texture(dust, uv * 2.4 + warp * 0.24).r;
	float grain = texture(dust, uv * 7.0 + clouds * 0.17).r;
	float band = exp(-abs(uv.y + (warp - 0.5) * 0.33) * 5.2);
	float filament = texture(dust, uv * vec2(12.0, 21.0) + vec2(grain * 0.26, clouds * 0.48)).r;
	float veil = 1.0 - 0.8 * smoothstep(0.54, 0.80, clouds * 0.67 + warp * 0.33);
	float mist = band * veil * smoothstep(0.21, 0.95, warp * 0.44 + clouds * 0.41 + grain * 0.27 + filament * 0.20);
	mist *= mix(0.41, 1.09, smoothstep(0.17, 0.66, length(p)));
	vec3 nebula = mix(vec3(0.09, 0.42, 0.79), vec3(0.58, 0.32, 0.64), smoothstep(0.24, 0.72, warp));
	vec4 points = stars(pixel + camera_drift * 0.3, layer_offsets.x, 10.0, 0.16 + 0.79 * mist, 0.58);
	vec4 mid = stars(pixel + camera_drift * 0.63, layer_offsets.y, 29.0, 0.29, 0.82);
	vec4 near_star = stars(pixel + camera_drift, layer_offsets.z, 74.0, 0.36, 1.18 + 0.32 * focus);
	points = mid.a > points.a ? mid : points;
	points = near_star.a > points.a ? near_star : points;
	if (focus > 0.0 && focus < 1.0) {
		// Keep pinpoint stars behind the defocused discs until the lens pull is nearly over.
		float mask = smoothstep(0.0, 0.27, focus) * (1.0 - smoothstep(0.68, 1.0, focus));
		points.a *= 1.0 - mask * texture(scene_coverage, UV).a;
	}
	float fog = (0.73 * mist) * (1.0 - light_mode * 0.68);
	float alpha = fog + points.a * (1.0 - fog);
	vec3 tint = mix(nebula, points.rgb, clamp(points.a / max(alpha, 0.001), 0.0, 1.0));
	alpha = min(alpha * presentation_strength, 1.0);
	if (focus > 0.0) {
		// A warm or blue fringe follows the illuminated limb. Narrow the bright arc
		// as the planet turns away and scatter a little of its light along the lens.
		vec2 q = (UV - framing.xy) * resolution / (resolution.y * max(framing.z, 0.001));
		float r = length(q);
		float height = max(0.0, r - 1.0);
		float lit = clamp(dot(q, illumination.xy) / max(0.001, r), 0.0, 1.0);
		float crescent = smoothstep(0.65, 1.5, 1.0 - illumination.z);
		float arc = pow(lit, 4.0 + 8.0 * crescent);
		float scatter = exp(-height * 5.0) * (0.034 + 0.18 * arc);
		vec2 flare = q - illumination.xy;
		float streak = exp(-abs(flare.y) * 81.0 - abs(flare.x) * 1.28);
		scatter += (0.12 + 0.25 * crescent) * (streak + exp(-7.8 * length(flare)));
		scatter *= (0.80 + effect_state.x * 0.26 + 0.22 * crescent);
		vec3 glow = mix(vec3(1.0, 0.54, 0.25), vec3(0.13, 0.61, 1.0), illumination.w);
		glow = mix(glow, vec3(0.98, 0.91, 0.75), streak * 0.74);
		// A brief response on the horizon keeps short tools visible during a tracking shot.
		float signal = abs(result_pulse);
		float reply = signal * exp(-abs(height - 0.12 * (1.0 - signal)) * 15.0);
		vec3 feedback = result_pulse < 0.0 ? error_color.rgb : success_color.rgb;
		float rim = focus * smoothstep(0.91, 1.0, r) * (scatter + 0.30 * reply);
		float opacity = rim + alpha * (1.0 - rim);
		tint = mix(tint, mix(glow, feedback, signal), rim / max(opacity, 0.001));
		alpha = opacity;
	}
	COLOR *= vec4(tint, alpha);
}
