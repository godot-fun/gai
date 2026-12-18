// Elevation: GEBCO_08. Night lights: square root of VIIRS radiance
// (NASA Black Marble 2016). Both ground maps: 4096 x 2048.
// https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/topography-bathymetry-maps/
// https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/
// MODIS Blue Marble, August 2004, Reto Stöckli / NASA GSFC. The unlit
// base map provides pigment and coastal water color, not baked relief.
// https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/base-map/
uniform sampler2D surface_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D night_lights : filter_linear_mipmap, repeat_enable;
uniform sampler2D terrain_height : filter_linear_mipmap, repeat_enable;

vec2 geo_uv(vec3 local) {
	float longitude = atan(local.x, local.z) / TAU + 0.5;
	float latitude = 0.5 - asin(clamp(local.y, -1.0, 1.0)) / PI;
	return vec2(longitude, clamp(latitude, 0.00055, 0.99945));
}

#include "weather.gdshaderinc"

// Gradient of the height field in the tangent plane. Correct the east-west
// spacing as a function of latitude before rotating to the camera frame.
vec3 mountain_normal(vec3 local, vec2 uv, float polar, float mip) {
	vec2 step_uv = exp2(mip) / vec2(4096.0, 2048.0);
	float east = textureLod(terrain_height, uv + vec2(step_uv.x, 0.0), mip).r;
	float west = textureLod(terrain_height, uv - vec2(step_uv.x, 0.0), mip).r;
	// Repeat across the antimeridian, but never wrap a slope sample
	// from one pole to the other.
	float south = textureLod(terrain_height, vec2(uv.x, min(1.0 - step_uv.y, uv.y + step_uv.y)), mip).r;
	float north = textureLod(terrain_height, vec2(uv.x, max(step_uv.y, uv.y - step_uv.y)), mip).r;
	vec3 tangent = normalize(vec3(local.z, 0.0, -local.x) + vec3(0.00001));
	vec3 slope = tangent * (east - west) / max(0.27, polar) + cross(local, tangent) * (north - south);
	return orientation * normalize(local - slope * (3.68 / exp2(mip)));
}

// The tiny data lights stay registered to land. Let them give way to actual
// topography as the camera moves closer, with no screen-fixed halftone.
float signal_dots(vec2 uv, float facing) {
	float zone = ((floor(uv.y * rows) + 0.5) / rows - 0.5) * PI;
	vec2 cells = vec2(max(1.0, round(2.0 * rows * cos(zone))), rows);
	vec2 tile = uv * cells;
	float cell = length(fract(tile) - 0.5);
	float seed = hash21(floor(tile));
	float width = min(0.42, 0.40 * rows / (PI * radius_px * max(0.15, facing)));
	float strength = (1.0 - smoothstep(0.23 - width, 0.27 + width, cell)) * (1.0 - width);
	return strength * smoothstep(0.25, 0.78, facing) * (0.35 + seed * 0.61);
}

// A three-dimensional gradient field avoids a flattened wave pattern
// when a particular coastline or a pole faces the camera.
vec3 wave_gradient(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1193, 0.1379));
	p += dot(p, p.yxz + 19.19);
	return 2.0 * fract((p.xxy + p.yxx) * p.zyx) - 1.0;
}

// Skew into a tetrahedral lattice and blend the four nearest gradients
// with compact radial weights. No UV seam or pole singularity.
float swell(vec3 q) {
	vec3 cell = floor(q + dot(q, vec3(1.0 / 3.0)));
	vec3 a = q - cell + dot(cell, vec3(1.0 / 6.0));
	vec3 rank = vec3(step(a.y, a.x), step(a.z, a.y), 1.0 - step(a.z, a.x));
	vec3 first = min(rank, 1.0 - rank.zxy);
	vec3 second = max(rank, 1.0 - rank.zxy);
	vec3 b = a - first + (1.0 / 6.0);
	vec3 c = a - second + (1.0 / 3.0);
	vec3 d = a - 0.5;
	vec4 w = max(vec4(0.0), 0.52 - vec4(dot(a, a), dot(b, b), dot(c, c), dot(d, d)));
	vec4 slope = vec4(dot(a, wave_gradient(cell)), dot(b, wave_gradient(cell + first)),
			dot(c, wave_gradient(cell + second)), dot(d, wave_gradient(cell + 1.0)));
	w *= w;
	return 36.0 * dot(w * w, slope);
}

// Short waves are sheared by the long swell and filtered when their
// footprint becomes subpixel. All three scales rotate with the planet.
vec2 wave_slope(vec3 local, float facing) {
	float span = radius_px * max(0.2, facing);
	vec3 wind = vec3(0.75, -0.35, 0.68);
	float wave = swell(local * 47.0 - wind * (0.28 * elapsed));
	float chop = swell(local * 214.0 + wave * 0.72 - wind * (0.54 * elapsed));
	float ripple = swell(local * 509.0 + wave * 1.8 - wind.zxy * (0.79 * elapsed));
	return vec2(0.45 * wave, wave) * smoothstep(56.0, 176.0, span)
			+ vec2(chop, -chop * 0.67) * smoothstep(185.0, 569.0, span)
			+ vec2(-0.71, 0.93) * ripple * smoothstep(385.0, 1121.0, span);
}

// Only one pilot can be above a given horizon. The moving reflection
// follows the local wave slopes rather than the projected light sprite.
vec3 orbital_reflection(vec3 normal, vec3 local, vec3 ray, float facing) {
	float warm = dot(normal, amber_pilot);
	float cool = dot(normal, blue_pilot);
	if (max(warm, cool) < 1.0 || orbital_light <= 0.0 || light_theme) {
		return vec3(0.0);
	}
	vec3 incoming = (warm > cool ? amber_pilot : blue_pilot) - normal;
	float distance_sq = dot(incoming, incoming);
	vec3 source = incoming * inversesqrt(distance_sq);
	float incidence = max(0.0, dot(normal, source));
	float attenuation = incidence * orbital_light / (0.13 + distance_sq);
	vec3 color = warm > cool ? signal_color : beam;
	float alignment = dot(reflect(ray, normal), source);
	float sheen = 0.0;
	if (alignment > 0.63) {
		vec2 wave = wave_slope(local, facing);
		vec3 facet = normalize(normal + vec3(wave, 0.0) * 0.115);
		float highlight = max(0.0, dot(reflect(ray, facet), source));
		sheen = smoothstep(0.63, 0.91, alignment) * (0.071 * pow(highlight, 78.0) + 0.023 * pow(highlight, 9.0));
	}
	return color * attenuation * (0.010 + sheen * (1.78 - facing));
}

// Broader along the light path than across it. The half-vector and Fresnel
// term keep the glint attached to the moving sun as the camera pulls back.
vec3 ocean(vec3 normal, vec3 local, vec3 ray, float facing, float mu, float shoal) {
	float day = smoothstep(-0.16, 0.48, mu);
	float fresnel = pow(max(0.0, 1.0 - facing), 4.0);
	vec3 deep = mix(vec3(0.012, 0.116, 0.31), cold, 0.13);
	vec3 shallow = mix(vec3(0.04, 0.55, 0.65), beam, 0.27);
	vec3 water = mix(deep, shallow, shoal * 0.79) * (0.103 + 0.33 * day + 0.28 * max(mu, 0.0));
	water += mix(cold, beam, 0.22) * fresnel * (0.06 + day * 0.25);
	if (mu > 0.0) {
		vec3 half_ray = normalize(key_light - ray);
		vec3 crosswind = normalize(cross(half_ray, key_light));
		vec3 wind = cross(crosswind, half_ray);
		vec2 slope = vec2(dot(normal, crosswind), dot(normal, wind));
		// Away from the reflection only the smooth sky term is visible.
		float near_glint = 1.0 - smoothstep(0.26, 0.54, dot(slope, slope));
		if (near_glint > 0.0) {
			slope += wave_slope(local, facing) * vec2(0.096, 0.128) * near_glint;
		}
		vec2 facet = slope * vec2(16.7, 8.1);
		float spread = dot(facet, facet);
		float sheen = 1.0 / (1.0 + 0.43 * spread);
		float sparkle = exp(-spread * 1.54) * (0.69 + 0.91 * sheen);
		float grazing = 0.84 + 1.04 * pow(1.0 - dot(key_light, half_ray), 3.0);
		vec3 glint = mix(vec3(1.0, 0.62, 0.29), vec3(1.0, 0.96, 0.86), smoothstep(0.08, 0.61, mu));
		water += (glint * (0.42 * sparkle + 0.15 * sheen) + vec3(0.29, 0.70, 1.0) * 0.23 * sheen) * grazing * smoothstep(0.0, 0.45, mu) * (0.40 + 0.60 * metering.y);
	}
	return water;
}

vec3 surface_radiance(vec3 normal, vec3 ray, vec2 p, float mip) {
	vec3 local = transpose(orientation) * normal;
	vec2 uv = geo_uv(local);
	float facing = max(0.0, -dot(ray, normal));
	float polar = max(0.015, cos(PI * (uv.y - 0.5)));
	float cap = exp2(max(0.0, mip)) / 1024.0;
	uv.y = clamp(uv.y, cap, 1.0 - cap);
	float mu = dot(normal, key_light);
	float day = smoothstep(-0.14, 0.56, mu);
	float night = 1.0 - smoothstep(-0.22, 0.11, mu);
	vec3 geography = textureLod(coast, uv, mip).rgb;
	float ground_mip = max(0.0, mip + 1.0);
	vec3 albedo = textureLod(surface_map, uv, ground_mip).rgb;
	float height = textureLod(terrain_height, uv, ground_mip).r;
	float distance_px = (geography.r - 0.5) * 20.0 * radius_px * TAU / 2048.0;
	float land = smoothstep(-0.74, 0.74, distance_px);
	// In a close pass the simplified outline becomes angular. Resolve
	// headlands from the higher resolution elevation and surface color.
	float detail = smoothstep(352.0, 1080.0, radius_px * facing);
	float coastal_band = 1.0 - smoothstep(0.047, 0.20, abs(geography.r - 0.5));
	float dry = smoothstep(-0.031, 0.020, albedo.r - albedo.b) * smoothstep(0.048, 0.24, albedo.r);
	float headland = max(dry, smoothstep(0.0009, 0.009, height));
	land = mix(land, headland, detail * coastal_band);
	float shore = bell(distance_px / 0.87) * smoothstep(0.08, 0.62, facing);
	float shadow = cloud_shadow(normal, mu, max(0.0, mip));
	vec3 daylight = mix(cold, beam, 0.61);
	vec3 white = mix(daylight, vec3(1.0), 0.81);
	vec3 water = vec3(0.0);
	if (land < 1.0) {
		float shoal = clamp(0.88 * smoothstep(0.08, 0.42, albedo.g) + 0.36 * bell((distance_px + 1.9) / 4.8), 0.0, 1.0);
		water = ocean(normal, local, ray, facing, mu, shoal);
		water += orbital_reflection(normal, local, ray, facing);
	}
	vec3 terrain = vec3(0.0);
	if (land > 0.0) {
		float relief = (geography.g - 0.502) * 2.0;
		vec3 rough = mountain_normal(local, uv, polar, ground_mip);
		float direct = max(0.0, dot(mix(normal, rough, 0.85), key_light)) * smoothstep(-0.15, 0.19, mu);
		float snow = max(smoothstep(0.59, 0.92, albedo.b), smoothstep(0.56, 0.84, height));
		float stone = smoothstep(0.02, 0.24, albedo.r - albedo.b) * (1.0 - snow);
		vec3 tundra = mix(vec3(0.048, 0.24, 0.27), daylight, 0.27);
		vec3 pigment = mix(tundra, vec3(0.49, 0.47, 0.38), 0.44 * stone);
		pigment = mix(pigment + albedo * 0.34, vec3(0.77, 0.86, 0.99), snow);
		float ridge = direct * (0.81 + height * 0.43) + relief * (0.08 + 0.48 * day);
		terrain = pigment * (0.037 + 0.15 * day + 0.82 * ridge);
		terrain += daylight * (0.036 + 0.089 * day + 0.071 * height);
		// Low-angle sunlight reaches mountain peaks while the valleys are dark.
		float dusk = bell((mu - 0.095) * 6.6);
		terrain += vec3(1.0, 0.53, 0.20) * dusk * direct * (0.23 + 0.88 * height);
	}
	vec3 base = mix(water, terrain, land) * shadow;
	float grid_strength = smoothstep(0.26, 0.97, reveal);
	if (!flyby) {
		base += grid_strength * daylight * land * signal_dots(uv, facing) * (0.21 + 0.067 * day + 0.11 * analysis);
		base += grid_strength * mix(beam, white, 0.24) * shore * (0.32 + 0.19 * day);
	}
	float city = textureLod(night_lights, uv, ground_mip).r;
	float block = textureLod(night_lights, uv, ground_mip + 1.78).r;
	float glow = textureLod(night_lights, uv, ground_mip + 3.44).r;
	float stars = city * (1.01 * city + 0.63) + block * 0.54 + glow * 0.36;
	float lights = smoothstep(0.04, 0.34, facing) * (0.09 + 1.49 * night);
	vec3 amber = mix(signal_color * vec3(1.0, 0.86, 0.81), vec3(1.0), 0.45 * city * city);
	base += amber * (stars + (flyby ? 0.0 : 0.165) * geography.b) * lights;

	if (flyby) {
		return max(vec3(0.0), base);
	}
	float degree = TAU * radius_px / 24.0 * max(0.13, facing);
	float grid = max(parallel(uv.x * 24.0, degree * polar), parallel(uv.y * 12.0, degree));
	grid *= smoothstep(0.12, 0.49, facing) * smoothstep(0.04, 0.36, polar);
	float sweep_distance = fract((sweep - atan(p.y, p.x)) / TAU) * TAU;
	float scan = exp(-sweep_distance * 3.3) * length(p);
	float wave = bell((p.y + 1.25 - phase_wave * 2.50) * 18.0);
	base += grid_strength * mix(cold, beam, 0.46) * grid * (0.066 + 0.11 * scan);
	base += grid_strength * beam * ((0.058 + analysis * 0.088) * scan + 0.089 * wave);
	return max(vec3(0.0), base);
}
