shader_type spatial;
render_mode unshaded;

#include "res://agent/views/visuals/solar_system/shaders/eclipse.gdshaderinc"
#include "res://agent/views/visuals/solar_system/shaders/geography.gdshaderinc"

uniform sampler2D earth_surface : repeat_enable, filter_linear_mipmap;
uniform sampler2D earth_coast : repeat_enable, filter_linear_mipmap;
uniform sampler2D earth_lights : repeat_enable, filter_linear_mipmap;
uniform sampler2D earth_clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D terrain_map : repeat_enable, filter_linear_mipmap;
uniform bool mapped_rock = false;
uniform float formation;
uniform float silhouette;
uniform int satellite_type = -1;
uniform float cloud_drift = 0.0;

uniform vec3 mineral_tint : source_color = vec3(1.0);

uniform float emit : hint_range(0, 16) = 0.0;
uniform float elapsed;
uniform float close_up = 0.0;
uniform vec4 color_1 : source_color = vec4(0.17, 0.55, 1.0, 1.0);
uniform float color_1_threshold : hint_range(0, 1) = 0.54;
uniform float color_1_glint : hint_range(0, 1) = 0.1;
uniform vec4 color_2 : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform float color_2_threshold : hint_range(0, 1) = 0.56;
uniform vec4 color_3 : source_color = vec4(0.34, 0.74, 0.5, 1.0);
uniform float color_3_threshold : hint_range(0, 1) = 0.6;
uniform vec4 color_4 : source_color = vec4(0.27, 0.62, 0.42, 1.0);
uniform float color_4_threshold : hint_range(0, 1) = 0.7;
uniform vec4 color_5 : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool noise_gaseous = false;
uniform float noise_gaseous_speed : hint_range(0, 0.1) = 0.0025;
uniform float noise_scale : hint_range(0.1, 10) = 1.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

uniform vec4 ignition;
uniform vec4 airburst;
uniform float backlight;
uniform bool is_sun = false;
uniform float radiance;
uniform bool ocean = false;
uniform bool rocky = false;
uniform bool haze = false;
uniform bool ice_giant = false;
uniform bool storm = false;
uniform bool ringed = false;
uniform sampler2D convection : repeat_enable, filter_linear_mipmap;

varying vec3 local;
varying vec3 local_light;

// Project along the three local axes so convection follows the spinning sphere across its poles.
float surface(sampler2D field, vec3 p, vec3 w) {
	return dot(w, vec3(texture(field, p.zy).r, texture(field, p.xz).r, texture(field, p.xy).r));
}

#include "res://agent/views/visuals/solar_system/shaders/worlds.gdshaderinc"
#include "res://agent/views/visuals/solar_system/shaders/cyclone.gdshaderinc"
#include "res://agent/views/visuals/solar_system/shaders/altitude.gdshaderinc"

#include "res://agent/views/visuals/solar_system/shaders/satellites.gdshaderinc"

void vertex() {
	local = VERTEX;
	if ((mapped_rock || satellite_type >= 0) && skim > 0.0) {
		VERTEX *= 1.0 + skim * relief_height(normalize(local));
	}
	local_light = -(MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * mat3(MODEL_MATRIX);
}

vec3 photosphere(vec3 p, vec3 w, float facing) {
	float t = elapsed * 0.018;
	float cells = surface(convection, p * 0.82 + vec3(t, -t, t), w);
	float granules = surface(noise, p * 1.3 + cells * 0.2 - t, w);
	float filaments = surface(convection, p * 3.8 + granules * 0.13 + t, w);
	float ridges = 1.0 - abs(filaments * 2.0 - 1.0);
	float heat = smoothstep(0.14, 0.89, cells * 0.64 + granules * 0.57 + ridges * 0.29 - 0.32);
	float magnetic = surface(convection, p * 0.46 + vec3(cells * 0.08, t, 0.0), w);
	heat -= 0.44 * smoothstep(0.70, 0.84, magnetic + (granules - 0.5) * 0.15);
	float limb = pow(1.0 - facing, 2.0);
	heat = clamp(heat + 0.185 * facing - 0.31 * limb + (emit - 1.15) * 0.08, 0.0, 1.0);
	vec3 flame = mix(vec3(1.0, 0.21, 0.025), vec3(1.0, 0.72, 0.18), smoothstep(0.0, 0.65, heat));
	flame = mix(flame, vec3(1.0, 0.99, 0.86), smoothstep(0.50, 1.0, heat));
	flame += vec3(0.0, 0.48, 0.21) * pow(limb, 4.0);
	// Resolve fine convection and dark magnetic cores as the exposure shortens.
	float plasma = surface(convection, p * 13.5 + vec3(t, cells, -t) + filaments * 0.16, w);
	float streaks = surface(noise, p * 5.7 + vec3(granules * 0.27, t, ridges * 0.11), w);
	float spots = smoothstep(0.737, 0.855, magnetic + (granules - 0.48) * 0.21);
	float hot = 0.47 * heat + 0.44 * plasma + 0.31 * streaks - 0.13 - 0.25 * limb;
	hot += (0.51 - abs(cells - 0.5)) * 0.17 - 0.29 * spots;
	vec3 fire = mix(vec3(0.55, 0.045, 0.006), vec3(1.0, 0.37, 0.025), smoothstep(-0.02, 0.45, hot));
	fire = mix(fire, vec3(1.0, 0.78, 0.21), smoothstep(0.40, 0.71, hot));
	fire = mix(fire, vec3(1.0, 0.996, 0.90), smoothstep(0.62, 1.01, hot));
	fire *= 1.0 - 0.64 * spots * spots;
	return mix(flame, fire + vec3(0.52, 0.45, 0.14) * pow(limb, 3.0), 0.46 + 0.54 * close_up);
}

vec3 palette(float d) {
	float width = (noise_gaseous || haze) ? 0.085 : 0.035;
	vec3 c = mix(color_1.rgb, color_2.rgb, smoothstep(color_1_threshold-width, color_1_threshold+width, d));
	c = mix(c, color_3.rgb, smoothstep(color_2_threshold-width, color_2_threshold+width, d));
	c = mix(c, color_4.rgb, smoothstep(color_3_threshold-width, color_3_threshold+width, d));
	return mix(c, color_5.rgb, smoothstep(color_4_threshold-width, color_4_threshold+width, d));
}

// Follow the sunlight back to the ring plane. The two dense bands are separated by
// a narrow window through which the surface receives direct light.
float ring_transmission(vec3 p, vec3 light) {
	float t = -p.y * sign(light.y) / max(abs(light.y), 0.001);
	float r = length(p.xz + light.xz * t) / 2.4;
	float penumbra = 0.025 + 0.022 * max(t, 0.0);
	float shadow = smoothstep(0.56 - penumbra, 0.56 + penumbra, r)
			* (1.0 - smoothstep(0.99 - penumbra, 0.99 + penumbra, r));
	float gap = 1.0 - smoothstep(0.0, 0.035 + penumbra, abs(r - 0.816));
	return 1.0 - step(0.0, t) * shadow * (0.55 - 0.28 * gap);
}

// Two scales of impacts cut into the same terrain. The shallow rims catch light
// from the side while the broad dark plains stay legible on the sunlit hemisphere.
float impact(float d) {
	float basin = smoothstep(0.12, 0.44, d);
	float rim = 1.0 - smoothstep(0.0, 0.081, abs(d - 0.39));
	return basin + 0.24 * rim;
}

float crater_height(vec3 p) {
	float medium = surface(noise, p * noise_scale, p * p);
	float small = surface(noise, p * (noise_scale * 2.97) + 0.25, p * p);
	return (0.011 * impact(medium) + 0.004 * impact(small)) / noise_scale;
}

// A centred sample along the light tangent captures the lit wall of a crater without
// imprinting the GPU's 2x2 derivative grid on the terminator in close-ups.
float rock_incidence(vec3 p, vec3 light) {
	float mu = dot(light, p);
	float span = clamp(0.52 * max(length(dFdx(p)), length(dFdy(p))), 0.006, 0.08);
	vec3 step_dir = (light - p * mu) * span;
	float toward = crater_height(normalize(p + step_dir));
	float away = crater_height(normalize(p - step_dir));
	return mu - (toward - away) / (2.0 * span);
}

void fragment() {
	vec3 p = normalize(local);
	vec3 weights = p * p;
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	if (is_sun && noise_gaseous) {
		ALBEDO = mix(photosphere(p, weights, facing), vec3(1.0, 0.99, 0.82), radiance * 0.79);
		if (ignition.w > 0.0) {
			float gap = length(p - ignition.xyz);
			float energy = exp(-gap * 8.1) + 1.4 * exp(-gap * gap * 149.0);
			ALBEDO = mix(ALBEDO, vec3(1.0, 0.98, 0.82), min(1.0, energy * ignition.w));
		}
	} else {
		float d = surface(noise, p * noise_scale, weights);
		// The Great Red Spot is attached to the rotating sphere, with the surrounding bands bent around it.
		float vortex = 2.0;
		vec2 spot_uv = vec2(0.0);
		if (storm) {
			vec3 offset = p - normalize(vec3(-0.28, -0.18, 0.95));
			spot_uv = vec2(dot(offset, vec3(0.959, 0.0, 0.283)) * 3.6, offset.y * 7.4);
			vortex = length(offset * vec3(3.6, 7.4, 3.6)) + 0.28 * (d - 0.5);
		}
		if (noise_gaseous) {
			// Differential jet speeds shear the cloud deck. Integrate along latitude rather
			// than scrolling a flat texture across the poles.
			float jet = sin(25.0 * p.y + 1.3 * sin(9.0 * p.y));
			float shift = 0.42 * sin(elapsed * noise_gaseous_speed * 33.0 + jet);
			vec3 flow = vec3(p.x * cos(shift) - p.z * sin(shift), p.y, p.z * cos(shift) + p.x * sin(shift));
			float ripples = surface(convection, flow * vec3(0.83, 3.9, 0.83), flow * flow);
			float lat = p.y + (0.085 * (d - 0.5) + 0.055 * (ripples - 0.5)) * (1.0 - p.y * p.y);
			// Narrow streams move at different speeds on either side of a jet.
			// Distort the latitude first so the fine filaments turn with the folds.
			if (storm || ringed) {
				vec3 advected = flow * vec3(1.8, 4.3, 1.8) + (ripples - 0.5) * 0.66;
				float billow = surface(convection, advected, flow * flow);
				float filaments = surface(convection, advected * 2.3 + (billow - 0.5) * 0.38, flow * flow);
				float eddy = (billow - 0.5) * 0.081 + (filaments - 0.5) * 0.032;
				float strength = (storm ? 1.0 : 0.36) * (1.0 - p.y * p.y);
				lat += eddy * strength * (0.52 + 0.48 * abs(jet));
				ripples += strength * (0.37 * (filaments - 0.5) + 0.42 * (billow - 0.5));
			}
			lat += (p.y + 0.18) * 0.9 * (1.0 - smoothstep(0.9, 1.9, vortex));
			float bands = texture(noise, vec2(elapsed * noise_gaseous_speed, lat * 1.65)).r;
			float fine = sin(lat * 134.0 + ripples * 3.5) * (1.0 - smoothstep(0.01, 0.045, fwidth(lat)));
			d = 0.50 + 0.49 * (bands - 0.5) + 0.24 * (ripples - 0.5) + 0.086 * sin(lat * 24.0) + 0.032 * fine;
			if (ice_giant) {
				d = 0.46 + 0.46 * (d - 0.50) + 0.095 * p.y + 0.14 * smoothstep(0.69, 0.8, ripples);
			}
		}
		vec3 pigment = palette(d) * mineral_tint;
		if (haze) {
			pigment = venus_clouds(p);
		}
		float sea = 0.0;
		float lights = 0.0;
		float weather = 1.0;
		if (ocean) {
			vec2 uv = earth_coordinates(p);
			float lod = earth_lod(p);
			vec3 earth = textureLod(earth_surface, uv, lod + 1.15).rgb;
			vec2 terrain = textureLod(earth_coast, uv, lod).rg;
			float coast = terrain.r;
			sea = 1.0 - smoothstep(0.38, 0.62, coast);
			float shoal = clamp(smoothstep(0.32, 0.56, coast) + 0.44 * smoothstep(0.07, 0.38, earth.g), 0.0, 1.0);
			vec3 water = mix(vec3(0.045, 0.22, 0.51), vec3(0.06, 0.48, 0.71), shoal);
			vec3 earth_land = (vec3(0.22, 0.30, 0.15) + earth * 0.98) * (0.62 + terrain.g * 0.76);
			earth_land = mix(earth_land, vec3(0.94, 0.98, 1.0), smoothstep(0.50, 0.86, earth.b));
			pigment = mix(earth_land, water, sea);
			lights = textureLod(earth_lights, uv, lod + 0.78).r;
			// Intersect the ray toward the star with the moving cloud shell.
			vec3 light = normalize(local_light);
			float mu = max(0.0, dot(p, light));
			float distance_to_cloud = sqrt(mu * mu + CLOUD_RADIUS * CLOUD_RADIUS - 1.0) - mu;
			vec3 site = normalize(p + light * distance_to_cloud);
			float bank = weather_density(earth_clouds, site, cloud_drift, lod + 0.42);
			weather = 1.0 - 0.61 * smoothstep(0.11, 0.85, bank) * smoothstep(0.0, 0.23, mu);
		}
		if (ice_giant) {
			pigment = noise_gaseous ? neptune_weather(p, d) : uranus_haze(p, d);
		}
		if (storm) {
			float twist = vortex * 4.4 + elapsed * 0.24 + 0.71 * (d - 0.5);
			vec2 spiral = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * spot_uv;
			float whorl = texture(convection, spiral * 0.6 + d * 0.13).r;
			vec3 rust = mix(vec3(0.56, 0.15, 0.085), vec3(1.0, 0.61, 0.31), smoothstep(0.03, 0.97, whorl));
			vec3 spot = mix(rust, vec3(1.0, 0.85, 0.61), smoothstep(0.49, 1.08, vortex + 0.31 * (whorl - 0.5)));
			pigment = mix(pigment, spot, 1.0 - smoothstep(0.99, 1.3, vortex));
		}
		if (ringed) {
			pigment = mix(pigment, vec3(0.99, 0.85, 0.59), 0.55);
		}
		// The star is at world zero. Use the same surface-to-star ray as the eclipse test.
		vec3 light_dir = normalize(VIEW_MATRIX[3].xyz - VERTEX);
		float incidence = dot(normalize(NORMAL), light_dir);
		if (rocky) {
			float maria = surface(convection, p * 0.39 + vec3(0.1, 0.2, 0.3), weights);
			float relief = surface(convection, p * 1.94, weights);
			float grit = surface(convection, p * 5.2, weights);
			float plain = 1.0 - smoothstep(0.385, 0.505, maria + 0.31 * (relief - 0.5));
			incidence = rock_incidence(p, normalize(local_light));
			float stone = 0.40 + 0.32 * relief + 0.38 * grit + 0.10 * impact(d) - 0.24 * plain;
			pigment = mineral_tint * vec3(1.0, 0.97, 0.93) * stone;
		}
		if (mapped_rock) {
			vec3 terrain = textureLod(terrain_map, earth_coordinates(p), earth_lod(p)).rgb;
			if (rocky) {
				incidence = mix(dot(normalize(NORMAL), light_dir), incidence, 0.46);
				pigment = mercury_basins(terrain.r, pigment);
				if (formation > 0.0) {
					incidence = mix(incidence, dot(normalize(NORMAL), light_dir), formation);
					pigment = mix(pigment, mercury_basins(terrain.r, vec3(0.57)), formation * 0.9);
				}
			} else {
				pigment = mars_surface(p, terrain);
			}
		}
		float heat = 0.0;
		if (satellite_type >= 0 && close_up > 0.0) {
			pigment = moon_land(p, pigment, close_up, heat);
			if (satellite_type == 1 || satellite_type == 2) {
				incidence = mix(incidence, dot(normalize(NORMAL), light_dir), close_up);
			}
		}
		if (skim > 0.0) {
			vec3 sunlight = normalize(local_light);
			if (mapped_rock || satellite_type >= 0) {
				illuminate_land(p, sunlight, pigment, incidence);
			} else if (haze || storm || ice_giant) {
				vec3 ray = normalize((mat3(INV_VIEW_MATRIX) * VIEW) * mat3(MODEL_MATRIX));
				pigment = mix(pigment, cloud_pass(p, ray, sunlight, pigment), skim);
			} else if (ocean) {
				float detail = surface(convection, p * 21.3 + 0.17, weights);
				float grain = surface(convection, p * 68.2, weights);
				pigment *= 1.0 + (0.64 * detail + 0.33 * grain - 0.49) * (1.0 - 0.84 * sea) * skim;
				// Resolve the broad night map into warm scattered lights. Preserve
				// dark gaps even over a dense city as it fills the foreground.
				float sparks = surface(convection, p * 234.0 + detail * 0.12, weights);
				float blocks = smoothstep(0.59, 0.79, 0.28 * grain + 0.75 * sparks);
				float glow = (0.10 * lights + 0.78 * sqrt(lights) * blocks) * (1.0 - sea);
				lights = mix(lights, glow, skim);
			}
		}
		bool superstorm = storm && tempest.z > 0.0 && vortex < 1.88;
		if (superstorm) {
			pigment = cyclone(spot_uv, pigment);
		}
		float day = sqrt(smoothstep(-0.20, 1.0, incidence));
		float dusk = smoothstep(-0.35, 0.12, incidence);
		float transmission = ringed ? ring_transmission(p, normalize(local_light)) : 1.0;
		if (ice_giant && !noise_gaseous) {
			transmission = uranus_ring_shadow(p, normalize(local_light));
		}
		float visibility = 1.0;
		if (occluder_count > 0) {
			visibility = stellar_visibility((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, incidence);
		}
		vec3 direct = vec3(1.03, 0.93, 0.82) * day * transmission * visibility * weather;
		vec3 fill = vec3(0.13, 0.18, 0.28) + vec3(0.17, 0.15, 0.16) * facing;
		if (ocean) {
			fill *= mix(vec3(0.62, 0.70, 0.94), vec3(1.13, 1.18, 1.32), dusk);
		}
		vec3 lit = pigment * (fill * (1.0 - 0.21 * close_up) + direct + 0.09 * dusk);
		float rim = pow(1.0 - facing, 3.7);
		float scatter = smoothstep(-0.14, 0.62, incidence);
		lit += rim * mix(vec3(0.07, 0.12, 0.23), vec3(1.0, 0.80, 0.52), scatter);
		if (haze) {
			lit += vec3(0.98, 0.56, 0.11) * pow(1.0 - facing, 1.65) * smoothstep(-0.47, 0.10, incidence);
		}
		if (ice_giant) {
			lit += vec3(0.04, 0.39, 0.89) * pow(1.0 - facing, 2.1) * (0.19 + 0.69 * scatter);
		}
		if (ocean) {
			float glint = pow(clamp(dot(reflect(-light_dir, normalize(NORMAL)), VIEW), 0.0, 1.0), 52.0);
			lit += vec3(1.0, 0.94, 0.79) * color_1_glint * glint * sea * 5.0 * weather * visibility;
			float night = 1.0 - smoothstep(-0.30 - 0.12 * skim, 0.04 - 0.12 * skim, incidence);
			lit += vec3(1.0, 0.62, 0.24) * (lights * 2.25 + lights * lights) * night;
			lit += vec3(0.08, 0.36, 0.78) * pow(1.0 - facing, 2.4) * (0.38 + 0.62 * dusk);
		}
		if (skim > 0.0) {
			float horizon = pow(1.0 - facing, 2.7);
			if (ocean) {
				float sunward = pow(max(0.0, dot(-VIEW, light_dir)), 18.0);
				float twilight = smoothstep(-0.36, 0.0, incidence);
				lit += vec3(1.0, 0.42, 0.13) * horizon * sunward * twilight * skim;
			} else if (mapped_rock && !rocky) {
				lit += vec3(0.92, 0.33, 0.11) * 0.54 * horizon * (0.25 + 0.75 * dusk) * skim;
			} else if (haze || storm || ice_giant) {
				lit *= 1.0 - 0.19 * skim * (1.0 - horizon);
			}
		}
		lit *= mix(0.77, 1.0, visibility);
		if (satellite_type == 5 && close_up > 0.0) {
			float seam = fault_distance(p);
			float ice = exp(-seam * 63.0) + 1.36 * exp(-seam * 310.0);
			vec3 wall = vec3(0.035, 0.41, 0.64) * ice * polar_cap(p);
			vec3 bounce = vec3(0.24, 0.32, 0.39) * (0.49 - 0.19 * p.x - 0.22 * p.y);
			lit += (wall * (0.51 + d * 0.65) + bounce * pigment) * close_up;
		}
		if (airburst.w > 0.0) {
			vec3 offset = airburst.xyz - p;
			float area = dot(offset, offset);
			float scattered = 0.0081 / (0.007 + area);
			float reflection = scattered * max(0.0, dot(p, normalize(offset)));
			lit += airburst.w * (vec3(0.21, 0.29, 0.49) * scattered + pigment * reflection);
		}
		if (backlight > 0.0) {
			float edge = exp(-facing * 5.7);
			lit = mix(lit, lit * vec3(0.12, 0.18, 0.29) + edge * vec3(0.029, 0.48, 0.83), backlight);
		}
		if (superstorm) {
			lit += storm_light(spot_uv);
		}
		// In the outward view the Sun is behind the camera. Expose the
		// fully illuminated planets for the highlights and keep limb contrast.
		if (formation > 0.0) {
			float falloff = 0.32 + 0.59 * pow(max(0.0, facing), 1.63);
			lit *= mix(1.0, falloff, formation);
		}
		lit += vec3(1.62, 0.27 + 0.12 * heat, 0.015) * heat;
		// Let bright cloud detail approach white gradually in the longer lens.
		vec3 high = max(lit - 0.64, vec3(0.0));
		vec3 shoulder = min(lit, vec3(0.64)) + 0.36 * (1.0 - exp(-high / 0.36));
		ALBEDO = mix(lit, shoulder, close_up) + pigment * emit;
		if (satellite_type == 0) {
			ALBEDO = mix(ALBEDO, vec3(0.003, 0.005, 0.012) + 0.036 * lit, silhouette);
		}
	}
}
