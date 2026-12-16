// Grayscale equirectangular data. Cloud density: MODIS (Reto Stöckli /
// NASA GSFC, 2048 x 1024). Elevation: GEBCO_08. Night lights: square root
// of VIIRS radiance (NASA Black Marble 2016). Both ground maps: 4096 x 2048.
// https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/topography-bathymetry-maps/
// https://science.nasa.gov/earth/earth-observatory/the-blue-marble-true-color-global-imagery-at-1km-resolution/
// https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/
uniform sampler2D cloud_density : filter_linear_mipmap, repeat_enable;
uniform sampler2D night_lights : filter_linear_mipmap, repeat_enable;
uniform sampler2D terrain_height : filter_linear_mipmap, repeat_enable;

const float LOW_CLOUD = 1.0105;
const float HIGH_CLOUD = 1.020;

vec2 geo_uv(vec3 local) {
	float longitude = atan(local.x, local.z) / TAU + 0.5;
	float latitude = 0.5 - asin(clamp(local.y, -1.0, 1.0)) / PI;
	return vec2(longitude, clamp(latitude, 0.00055, 0.99945));
}

vec2 weather_uv(vec3 point, float band) {
	vec3 local = transpose(orientation) * normalize(point);
	vec2 uv = geo_uv(local);
	float wind = 0.0031 * elapsed;
	uv.x -= wind * (0.81 + 0.47 * band) + 0.012 * sin(local.y * 9.0 + 0.17 * elapsed);
	uv.y = clamp(uv.y + 0.002 * sin(local.x * 14.0 + elapsed * 0.14), 0.002, 0.998);
	return uv;
}

// The illumination and shadow lookups use the same rotating weather.
float shadow_on_ground(vec3 hit, float cosine, float mip) {
	float climb = sqrt(max(0.0, cosine * cosine + LOW_CLOUD * LOW_CLOUD - 1.0)) - cosine;
	vec2 uv = weather_uv(hit + key_light * climb, 0.0);
	float density = textureLod(cloud_density, uv, mip + 0.68).r;
	return 1.0 - smoothstep(0.02, 0.79, density) * smoothstep(0.0, 0.27, cosine) * 0.62;
}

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
	float height = textureLod(terrain_height, uv, ground_mip).r;
	float distance_px = (geography.r - 0.5) * 20.0 * radius_px * TAU / 2048.0;
	float land = smoothstep(-0.74, 0.74, distance_px);
	float shore = bell(distance_px / 0.87) * smoothstep(0.08, 0.62, facing);
	float relief = (geography.g - 0.502) * 2.0;
	vec3 rough = mountain_normal(local, uv, polar, ground_mip);
	float direct = max(0.0, dot(mix(normal, rough, 0.85), key_light)) * smoothstep(-0.15, 0.19, mu);
	float shadow = shadow_on_ground(normal, mu, mip);
	vec3 daylight = mix(cold, beam, 0.61);
	vec3 white = mix(daylight, vec3(1.0), 0.81);
	float clear = smoothstep(0.01, 0.38, mu);
	vec3 water = cold * (0.051 + 0.19 * max(0.0, mu));
	water += mix(cold, beam, 0.7) * (0.034 + 0.14 * day) * bell((distance_px + 1.9) / 3.8);
	// An elongated sun path breaks up across ripples. Fetch subpixel
	// roughness at the filtered footprint instead of white noise per frame.
	vec2 sea_uv = uv * vec2(2.0, 4.0) + vec2(0.37, 0.19 + 0.0025 * elapsed);
	float swell = textureLod(cloud_density, sea_uv, mip + 0.76).r;
	vec3 half_ray = normalize(key_light - ray);
	vec3 deviation = normal - half_ray;
	float across = dot(deviation, vec3(key_light.y, -key_light.x, 0.0));
	float roughness = dot(deviation, deviation) + 1.82 * across * across;
	float spec = exp(-roughness * (54.0 + 143.0 * swell));
	water += mix(beam, white, 0.56) * clear * (0.21 * exp(-roughness * 7.1) + (0.26 + 1.26 * swell) * spec);
	float ice = smoothstep(0.43, 0.77, height) + smoothstep(0.91, 0.99, abs(local.y));
	vec3 terrain = mix(cold, beam, 0.69) * (0.052 + 0.36 * direct + 0.068 * day);
	terrain += mix(daylight, white, 0.55) * (0.39 * ice * direct + 0.26 * height * day);
	terrain += daylight * (relief * 0.25 * (0.17 + day) + 0.056 * height);
	// The low sun picks out high, sun-facing ridges at the terminator.
	float dusk = bell((mu - 0.15) * 5.4) * (0.42 + 0.58 * (1.0 - sunlight_amount()));
	terrain += vec3(1.0, 0.58, 0.31) * dusk * direct * (0.18 + 0.50 * height);
	terrain += vec3(0.58, 0.54, 0.53) * day * (0.054 + 0.23 * height);
	vec3 base = mix(water, terrain, land) * shadow;
	if (!flyby) {
		base += daylight * land * signal_dots(uv, facing) * (0.26 + 0.39 * day + 0.15 * analysis);
		base += mix(beam, white, 0.24) * shore * (0.32 + 0.32 * day);
	}
	float city = textureLod(night_lights, uv, ground_mip).r;
	float block = textureLod(night_lights, uv, ground_mip + 1.78).r;
	float glow = textureLod(night_lights, uv, ground_mip + 3.44).r;
	float stars = city * (1.01 * city + 0.63) + block * 0.54 + glow * 0.36;
	float lights = smoothstep(0.04, 0.34, facing) * (0.21 + 1.27 * night);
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
	base += mix(cold, beam, 0.46) * grid * (0.086 + 0.14 * scan);
	base += beam * ((0.11 + analysis * 0.21) * scan + 0.15 * wave);
	return max(vec3(0.0), base);
}

// Two intersections, two wind speeds. The sun-facing side of a cloud
// catches a silver edge while the interior casts a soft shadow below.
vec3 weather(vec3 base, vec3 ray, float impact_squared, float mip) {
	vec3 low = shell_hit(ray, impact_squared, LOW_CLOUD);
	vec2 uv = weather_uv(low, 0.0);
	float water = textureLod(cloud_density, uv, mip).r;
	float detail = textureLod(cloud_density, uv, mip + 1.08).r;
	float mu = dot(normalize(low), key_light);
	float sunlight = smoothstep(-0.21, 0.49, mu);
	vec2 light_uv = weather_uv(low + key_light * 0.009, 0.0);
	float occluder = textureLod(cloud_density, light_uv, mip + 0.4).r;
	float edge = max(0.0, water - occluder);
	vec3 cirrus = shell_hit(ray, impact_squared, HIGH_CLOUD);
	float high = textureLod(cloud_density, weather_uv(cirrus, 1.0), mip + 0.2).r;
	float vapor = smoothstep(0.29, 0.98, high);
	// Break up the bright edges at sub-cloud scale. Integer tiling keeps
	// turbulence continuous across the date line as the weather rotates.
	float grain = textureLod(cloud_density, uv * vec2(4.0, 5.0), mip + 1.18).r;
	float mist = max(0.0, water + 0.56 * water * (1.0 - water) * (grain - 0.30));
	float opacity = 0.16 * mist + 0.69 * smoothstep(0.08, 0.88, mist);
	float cover = 1.0 - smoothstep(0.996, 1.012, impact_squared);
	vec3 blue = mix(cold, beam, 0.63);
	vec3 cloud = mix(blue, vec3(1.0), 0.71 * sunlight + 0.08);
	float golden_hour = bell((mu - 0.01) * 6.5) * (0.08 + 0.46 * (1.0 - sunlight_amount()));
	cloud = mix(cloud, vec3(1.0, 0.62, 0.39), golden_hour);
	float exposure = (0.12 + 0.96 * sunlight) * (0.76 + 0.89 * (mist - detail) - 0.19 * occluder);
	vec3 result = mix(base, cloud * exposure, opacity * cover);
	result += cloud * edge * sunlight * (0.39 + 0.35 * water) * cover;
	return result + mix(blue, vec3(1.0), 0.46) * vapor * (0.044 + 0.22 * sunlight) * cover;
}
