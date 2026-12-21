#include "res://agent/views/visuals/stellar_field/sf_gas.gdshaderinc"

// Optical sources, lensed plasma and the expanding wave are drawn into the field.
// The backbuffer here contains only sky, gas and point sprites.
#ifndef SF_INK
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float unit = 0.5;
uniform float roll = 0.0;
uniform float inclination = 0.24;
uniform float time = 0.0;
uniform float form_weights[10];
uniform float collapse = 0.0;
uniform float blast_age = 99.0;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform float flash = 0.0;
uniform float finale = 0.0;

vec4 sf_radiance(float temperature, float heat, float power) {
	return vec4(sf_star_tint(temperature, heat), 1.0) * power;
}

float sf_cross(vec2 p, float width) {
	vec2 axes = abs(p);
	return exp(-min(axes.x, axes.y) / width - 6.4 * max(axes.x, axes.y));
}

// The same aperture lights a distant nucleus, the central star and the last spark.
vec4 sf_glare(vec2 p, float temp, float pixel) {
	float r = length(p);
	float width = max(0.0018, pixel * 0.72);
	float spikes = sf_cross(sf_rotate(p, -0.19), width) + 0.38 * sf_cross(sf_rotate(p, 0.595), width);
	float diffraction = 0.31 * exp(-210.0 * abs(p.y) - 3.8 * abs(p.x));
	float glow = 0.38 * exp(-r * 16.0) + 0.14 * exp(-r * 4.8);
	float core = 1.6 * exp(-r * 63.0);
	return sf_radiance(temp, 0.04, glow + diffraction * 0.59) + sf_radiance(temp, 0.87, core + spikes * 0.60);
}

// A prominence loops out of the photosphere at two nearby footpoints.
float sf_prominence(vec2 p, float phase, float noise) {
	vec2 q = sf_rotate(p, phase);
	float cycle = 0.5 + 0.5 * sin(time * 1.08 + phase * 16.3);
	float height = 0.12 + 0.32 * cycle;
	vec2 loop = (q - vec2(0.93, 0.0)) / vec2(height, 0.084 + 0.13 * cycle);
	loop.y += 0.49 * loop.x + 0.29 * (noise - 0.5);
	float arc = length(loop);
	float prominence = sf_gauss((arc - 0.96) * 11.0) + 0.56 * sf_gauss((arc - 1.23) * 9.0);
	return (0.57 + 0.43 * cycle) * (prominence + 0.31 * sf_gauss((arc - 1.12) * 2.1));
}

vec4 sf_sun(vec2 p, float pixel) {
	float r = length(p);
	if (r > 4.4) {
		return vec4(0.0);
	}
	vec2 dir = p / max(r, 0.001);
	vec2 uv = sf_rotate(dir, time * 0.055);
	float plume = sf_fbm(uv * 6.0 + vec2(r * 2.3 - time * 0.41, 0.0));
	float filament = sf_noise(uv * 58.0 + plume * 3.2);
	float spicule = sf_noise(uv * 97.0 + 2.3 * filament + r * 8.36);
	float wind = sf_fbm(sf_rotate(uv, 0.21 * r) * 8.6 + vec2(r * 2.58 - time * 0.57, plume));
	float rays = (0.21 + 1.68 * plume * filament) * exp(-abs(r - 1.0) * (5.1 - plume * 3.9));
	float rim = sf_gauss((r - 1.007 + 0.028 * plume) / max(pixel, 0.023));
	float envelope = 1.0 - smoothstep(2.0, 4.4, r);
	vec4 color = sf_radiance(0.84, 0.0, (0.32 * rays + 0.12 * exp(-r * 0.71)) * envelope);
	color += sf_radiance(0.97, 0.5, (0.24 + 0.48 * spicule) * rim);
	float corona = sf_gauss((r - 1.04) * 1.3) * (0.17 + 0.83 * spicule);
	color += sf_radiance(0.76, 0.03, (0.079 + 0.54 * wind * plume) * corona);
	if (r > 0.98 && r < 1.65) {
		float loops = sf_prominence(p, 0.35 + 0.13 * sin(time * 0.32), filament);
		loops += sf_prominence(p, 3.56 + 0.16 * cos(time * 0.23), filament);
		loops += sf_prominence(p, 1.83 + 0.113 * sin(time * 0.21), plume) * 0.68;
		color += sf_radiance(0.80, 0.12, loops * 0.68 * (0.41 + 0.73 * filament));
	}
	if (r < 1.03) {
		// Project convection through a sphere and foreshorten it at the limb.
		float z = sqrt(max(1.0 - dot(p, p), 0.0));
		vec3 face = sf_rot_y(vec3(p, z), time * 0.13);
		vec3 convection = sf_turbulence(face * 5.91 + vec3(0.0, time * 0.147, 0.0));
		float flame = sf_cloud_noise(face * 52.0 + 4.3 * convection.y + vec3(0.0, 0.0, time * 0.41));
		float fire = smoothstep(0.28, 0.72, dot(convection, vec3(0.53, 0.14, 0.16)) + 0.17 * flame);
		float heat = 0.29 * fire + 0.36 * z;
		float photosphere = 0.16 + 0.37 * fire + 0.43 * z;
		float edge = 1.0 - smoothstep(0.982, 1.022, r);
#ifdef SF_INK
		color += sf_radiance(0.84 + 0.10 * fire, 0.04, (0.30 + 0.26 * fire - 0.15 * z) * edge);
#else
		color += sf_radiance(0.73 + 0.23 * fire, heat, photosphere * edge);
#endif
	}
	return color;
}

// A narrow pair of helical outflows. Stream knots propagate away from the poles
// while the cooler sheath widens and slowly precesses.
vec4 sf_outflow(vec2 p) {
	float h = abs(p.y);
	float width = 0.014 + 0.009 * h + 0.006 * h * h;
	float x = p.x * sign(p.y) / width + 0.63 * sin(1.96 * h - time * 0.72);
	if (abs(x) > 5.6 || h < 1.26 || h > 6.6) {
		return vec4(0.0);
	}
	float t = h - time * 0.88 + 2.6 * sign(p.y);
	float stream = sf_noise(vec2(x * 0.57, t * 2.4));
	float winding = 0.68 * sin(5.8 * h - time * 1.74 + stream);
	float ribbon = sf_gauss((x - winding) * 3.7) + 0.72 * sf_gauss((x + winding) * 3.2);
	float halo = sf_gauss(x * 0.49);
	float envelope = smoothstep(1.26, 1.86, h) * (1.0 - smoothstep(1.95, 6.6, h));
	float knots = smoothstep(0.19, 0.88, stream);
	float emission = halo * (0.026 + 0.054 * knots) + ribbon * (0.035 + 0.13 * knots);
	return sf_radiance(0.055 + 0.22 * stream, knots * 0.49, emission * envelope);
}

// The far side rides over the shadow, the returning image hugs the photon orbit.
// All dimensions are measured in projected horizon radii, including the AA width.
vec4 sf_horizon(vec2 p, float pixel) {
	float r = length(p);
	if (r > 7.6 || r < 0.92) {
		return vec4(0.0);
	}
	vec2 dir = p / max(r, 0.001);
	float approach = 0.5 - 0.5 * dir.x;
	float beam = 0.54 + 0.71 * approach;
	float doppler = smoothstep(0.17, 0.87, approach);
	float arch = max(-dir.y, 0.0);
	float arc = r - 1.051 - (0.149 + 0.31 * inclination) * arch * arch;
	float photon = sf_gauss((r - 1.013) / max(0.014, pixel));
	float filament = sf_gauss(arc / max(0.023, pixel)) + 0.26 * sf_gauss(arc * 9.0);
	float turbulence = sf_fbm(sf_rotate(dir, -time * 0.56) * 6.7 + r * 14.0);
	float hot = smoothstep(0.18, 0.77, turbulence);
	vec4 color = sf_radiance(0.93, 0.78, photon * (0.63 + hot * 0.66));
	color += sf_radiance(0.85, 0.13, filament * (0.31 + hot * 0.55) + 0.24 * exp(-abs(arc) * 4.4));
	color += sf_radiance(0.71, 0.0, 0.12 * exp(-abs(r - 1.02) * 2.9));

	// Foreshortened orbits, displaced upwards on the far side. Advect the
	// streaks in azimuth without an atan seam through the approaching limb.
	float lift = (0.945 - 0.61 * inclination) * exp(-0.42 * p.x * p.x) * (1.0 - smoothstep(-0.53, 0.38, p.y));
	vec2 disk = vec2(p.x, (p.y + lift) / (0.088 + 0.66 * inclination));
	float orbit = length(disk);
	if (orbit < 7.0) {
		vec2 around = sf_rotate(disk / max(orbit, 0.001), -time * 0.62 + orbit * 1.36);
		float lanes = sf_fbm(around * 3.6 + vec2(orbit * 6.7, time * 0.31));
		float streaks = sf_noise(around * 9.0 + orbit * 31.0 + lanes * 1.6);
		float structure = smoothstep(0.26, 0.82, lanes * 0.72 + 0.28 * streaks);
		float disk_light = smoothstep(0.96, 1.45, orbit) * exp(-abs(orbit - 1.68) * 0.65);
		disk_light *= (0.19 + 0.64 * structure) * (1.0 - smoothstep(4.7, 7.0, orbit));
		float hot_lane = sf_gauss((orbit - 1.58 + 0.035 * lanes) * 12.0);
		float thermal = mix(0.82, 0.09, doppler * smoothstep(1.52, 4.7, orbit));
		color += sf_radiance(thermal, 0.05 + 0.43 * structure, disk_light + hot_lane * 0.20);
	}
	return color * beam + sf_outflow(p);
}

// The pressure front outruns the gas. Fast, thin blue sheets peel away
// from a warmer knotty rim. Lock the turbulence to directions on the shell.
vec4 sf_shock(vec2 p, float pixel) {
	float r = length(p);
	float radius = max(shock_radius, pixel);
	if (abs(r - radius) > 0.38 * radius) {
		return vec4(0.0);
	}
	vec2 dir = p / max(r, pixel);
	float ripple = sf_fbm(dir * 8.4);
	float depth = r / radius - 0.98;
	float curl = sf_fbm(dir * 24.0 + vec2(7.2 * ripple, depth * 5.3 - blast_age * 0.57));
	vec2 flow = sf_rotate(dir, depth * (ripple - 0.27) * 0.63);
	float spark = sf_fbm(flow * 62.0 + 2.83 * curl + vec2(depth * 3.2));
	float wave = depth + 0.147 * (ripple - 0.5) + 0.037 * (curl - 0.5);
	float width = max(0.95 * pixel / radius, 0.0041);
	float crest = sf_gauss(wave / width);
	float echo = sf_gauss((wave + 0.032 + 0.077 * (curl - 0.5)) / (1.84 * width));
	float wisps = sf_gauss((wave + 0.091 + 0.21 * (ripple - 0.5)) * 46.0);
	float corona = sf_gauss(wave / (0.017 + 0.123 * spark * spark));
	float jet = sf_gauss((wave - 0.052) * 10.0) * smoothstep(0.59, 0.88, spark) * 0.63;
	float filaments = smoothstep(0.13, 0.80, 0.52 * ripple + 0.48 * curl);
	float gap = 0.067 + 1.15 * filaments * filaments;
	vec4 light = sf_radiance(0.93, 0.42, 0.84 * crest + 0.39 * corona + 0.86 * jet);
	light += sf_radiance(0.05, 0.23, 0.71 * echo + 0.10 * corona + 0.49 * wisps * spark);
	light += sf_radiance(0.39, 0.03, sf_gauss((wave + 0.11) * 7.1) * curl * 0.22);
	return light * (0.47 + 1.88 * spark) * gap * shock_strength;
}

void fragment() {
	vec2 d = (UV - hole_center) * vec2(resolution.x / resolution.y, 1.0);
	float pixel = 1.0 / resolution.y;
	float rs = max(hole_radius, pixel);
	float scale = max(unit, pixel);
	vec2 local = sf_rotate(d, roll);
	vec4 light = vec4(0.0);
#ifndef SF_INK
	// Broad scattered light stays local to the bright structures of the field.
	float lod = clamp(log2(resolution.y / 800.0), -0.75, 1.25);
	vec3 scatter = textureLod(screen_texture, SCREEN_UV, 1.8 + lod).rgb * 0.39;
	scatter += textureLod(screen_texture, SCREEN_UV, 3.5 + lod).rgb * 0.46;
	scatter += textureLod(screen_texture, SCREEN_UV, 5.4 + lod).rgb * 0.43;
	light.rgb += max(vec3(0.0), scatter - 0.002);
#endif
	float settled = (1.0 - smoothstep(0.05, 0.72, collapse)) * smoothstep(2.30, 3.38, blast_age);
	float nucleus = form_weights[1] + form_weights[0] * 0.45;
	if (nucleus * settled > 0.001) {
		light += sf_glare(d / scale, 0.93, pixel / scale) * nucleus * settled;
	}
	if (form_weights[7] * settled > 0.001) {
		float sun_radius = scale * 0.156;
		light += sf_sun(local / sun_radius, pixel / sun_radius) * form_weights[7] * settled;
	}
	float gem = 0.86 * form_weights[2] + 0.69 * form_weights[6];
	if (gem * settled > 0.001) {
		light += sf_glare(d / (scale * 0.68), 0.07, pixel / scale) * gem * settled;
	}
	if (hole_strength > 0.001) {
		light += sf_horizon(local / rs, pixel / rs) * hole_strength * (1.0 - smoothstep(0.81, 1.0, finale));
	}
	if (shock_strength > 0.001) {
		light += sf_shock(d, pixel) * smoothstep(0.0, 0.12, blast_age);
	}
	float ignition = form_weights[0] * sf_gauss((time - 0.43) * 3.6);
	float spark = smoothstep(0.57, 0.98, finale) + ignition * 1.86 + flash * 1.65 + shock_strength * 0.58;
	if (spark > 0.001) {
		light += sf_glare(d / (0.38 + 0.54 * shock_strength), 0.14, pixel * 2.2) * spark;
	}

#ifdef SF_INK
	COLOR = vec4(light.rgb / max(light.a, 0.001), min(light.a, 0.96));
#else
	COLOR = vec4(light.rgb, 1.0);
#endif
}
