shader_type canvas_item;
render_mode unshaded;

uniform sampler2D dust : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_coverage : filter_linear, repeat_disable;
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform mat3 camera_basis = mat3(1.0);
uniform vec2 ndc_scale = vec2(1.0, 1.0);
uniform vec3 layer_offsets = vec3(0.0);
uniform vec4 effect_state = vec4(0.0, 0.18, 0.0, 0.0); // activity, color, failure, elapsed
uniform vec4 accent_color : source_color = vec4(0.38, 0.72, 1.0, 1.0);
uniform vec4 base_color : source_color = vec4(0.88, 0.92, 0.96, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform vec4 success_color : source_color;
uniform float result_pulse;
uniform vec4 framing; // projected centre, radius in screen heights, lens pull
uniform vec4 illumination; // image-space sunlight, phase cosine, directional visibility
uniform vec4 limb_color : source_color;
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
		if (scale > 60.0 && magnitude > 0.72) {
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

// Stereographic projection preserves circular point-spread profiles. Overlap
// two charts across the galactic equator to avoid both seams and singular poles.
vec4 star_chart(vec3 direction, float side, float pixel_angle, float mist) {
	float scale = 1510.0 / (1.0 + side * direction.y);
	vec2 pixel = direction.xz * scale + 881.0 * side;
	float footprint = clamp(scale * pixel_angle, 0.54, 4.0);
	vec4 field = stars(pixel, layer_offsets.x, 10.0, 0.115 + 0.68 * mist, 0.51 * footprint);
	vec4 mid = stars(pixel, layer_offsets.y, 27.0, 0.32, 0.75 * footprint);
	vec4 bright = stars(pixel, layer_offsets.z, 79.0, 0.42, 1.23 * footprint);
	field = mid.a > field.a ? mid : field;
	field = bright.a > field.a ? bright : field;
	float unresolved = smoothstep(1.22, 3.86, footprint);
	field.a *= (1.0 - 0.81 * unresolved) * (1.0 - 0.26 * smoothstep(0.65, 1.15, footprint));
	return field;
}

void fragment() {
	float focus = framing.w;
	vec2 screen = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) * ndc_scale;
	vec3 view_ray = vec3(screen, -1.0);
	vec3 ray = camera_basis * normalize(view_ray);
	float pixel_angle = 2.0 * ndc_scale.y / (resolution.y * length(view_ray));
	vec3 north = normalize(vec3(-0.38, 0.86, -0.33));
	vec3 east = normalize(cross(north, vec3(0.0, 0.0, 1.0)));
	vec3 dir = ray * mat3(east, north, cross(east, north));
	// Integral repetitions around longitude keep the dust lanes continuous at ±π.
	vec2 uv = vec2(atan(dir.x, dir.z + 0.0000001) / TAU, dir.y);
	float warp = textureLod(dust, uv * vec2(3.0, 0.86) + 0.36, 0.0).r;
	float clouds = textureLod(dust, uv * vec2(7.0, 1.86) + warp * 0.24, 0.0).r;
	float grain = textureLod(dust, uv * vec2(19.0, 4.8) + clouds * 0.17, log2(max(1.0, pixel_angle * 2048.0))).r;
	float filament = textureLod(dust, uv * vec2(44.0, 10.0) + vec2(grain * 0.26, clouds * 0.48), log2(max(1.0, pixel_angle * 4096.0))).r;
	float latitude = abs(uv.y + (warp - 0.5) * 0.31);
	float band = exp(-latitude * 6.2);
	float veil = 1.0 - 0.83 * smoothstep(0.54, 0.80, clouds * 0.67 + warp * 0.33);
	float mist = band * veil * smoothstep(0.21, 0.95, warp * 0.44 + clouds * 0.41 + grain * 0.27 + filament * 0.20);
	mist *= 0.76 + 0.49 * smoothstep(0.16, 0.71, length(UV - 0.5));
	vec3 nebula = mix(vec3(0.08, 0.35, 0.73), vec3(0.59, 0.27, 0.53), smoothstep(0.24, 0.72, warp));
	nebula += vec3(0.45, 0.34, 0.20) * (0.56 * filament + 0.37 * grain) * band;
	float north_weight = smoothstep(-0.135, 0.135, dir.y);
	vec4 points = vec4(0.0);
	if (north_weight > 0.0) {
		points = star_chart(dir, 1.0, pixel_angle, mist);
		points.a *= sqrt(north_weight);
	}
	if (north_weight < 1.0) {
		vec4 other = star_chart(dir, -1.0, pixel_angle, mist);
		other.a *= sqrt(1.0 - north_weight);
		points = other.a > points.a ? other : points;
	}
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
		float arc = pow(lit, 4.0 + 8.0 * crescent) * illumination.w;
		float scatter = exp(-height * 5.0) * (0.034 + 0.18 * arc);
		vec2 flare = q - illumination.xy;
		float streak = exp(-abs(flare.y) * 81.0 - abs(flare.x) * 1.28);
		scatter += illumination.w * (0.12 + 0.25 * crescent) * (streak + exp(-7.8 * length(flare)));
		scatter *= (0.80 + effect_state.x * 0.26 + 0.22 * crescent);
		vec3 glow = limb_color.rgb;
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
