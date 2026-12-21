// World composite: black hole (optionally smeared radially as the camera dives),
// the space-time tunnel past the horizon, the wormhole mouth opening onto the
// parallel universe, and the implosion used when reality is rebuilt.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D bh_tex : filter_linear, repeat_disable;
uniform sampler2D uni_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float u_bh_mix = 1.0;
uniform float u_uni_mix = 0.0;
uniform float u_streak = 0.0;
uniform float u_tunnel = 0.0;
uniform float u_travel = 0.0;
uniform float u_hue = 0.0;
uniform float u_collapse = 0.0;
uniform float u_aperture = 0.0;
uniform float u_implode = 0.0;
uniform float u_aspect = 1.777;
uniform vec2 u_bh_uv = vec2(0.5);
uniform float u_res_y = 720.0;

#include "res://agent/views/visuals/event_horizon/eh_encounter.gdshaderinc"

// Observer travel, exposure strength, roll and focal length in heights.
uniform vec4 u_flight;

// The line of sight intersects a column of illuminated gas. Its axial
// coordinate increases with the path of the camera, so individual folds
// expand away from the point of aim as the observer flies through them.
vec3 wind_at(vec2 delta, float r) {
	float depth = 2.42 * u_flight.w / max(length(delta), 0.001) / 21.0;
	float angle = atan(delta.y, delta.x + 1e-6) - u_flight.z;
	float turns = (angle - 0.41 * depth) / EH_TAU;
	float travel = depth + u_flight.x;
	float lod = max(0.0, log2(490.0 / max(1.0, u_res_y * length(delta))));
	vec3 eddy = textureLod(noise_tex, vec2(2.0 * turns, 0.344 * depth), lod).rgb;
	float yaw = turns + 0.012 * eddy.r + 0.009 * eddy.g;
	vec3 gas = textureLod(noise_tex, vec2(4.0 * yaw, 0.25 * travel), lod + 0.64).rgb;
	vec3 lace = textureLod(noise_tex, vec2(19.0 * yaw + gas.r * 0.11, 0.29 * depth + 0.5 * u_flight.x), lod + 1.4).rgb;
	vec3 filament = textureLod(noise_tex, vec2(52.0 * yaw + lace.r * 0.12, 0.35 * depth + 0.75 * u_flight.x), lod + 2.2).rgb;
	float stream = smoothstep(0.45, 0.83, gas.r * 0.96 + 0.21 * eddy.g);
	float stripe = smoothstep(0.28, 0.76, 0.77 * lace.r + 0.54 * filament.g);
	float streak = pow(1.26 * filament.r, 4.0) * pow(1.2 * lace.g, 2.0);
	float web = pow(1.45 * filament.g, 3.0) * smoothstep(0.25, 0.7, lace.g);
	float silk = exp(-abs(filament.r + 0.13 * lace.b - 0.65) * 54.0);
	float exposure = pow(stream, 1.83) * (0.004 + 0.074 * stripe + 0.147 * streak + 0.38 * web + 0.35 * silk * stripe);
	float hue = smoothstep(0.29, 0.71, eddy.r + 0.35 * sin(angle * 2.0 - 1.1));
	vec3 tint = mix(vec3(0.044, 0.35, 1.0), vec3(1.0, 0.28, 0.033), hue);
	return tint * exposure * smoothstep(1.08, 2.94, r);
}

vec3 observer_light(vec2 uv, vec3 scene) {
	vec2 delta = (uv - u_bh_uv) * vec2(u_aspect, 1.0);
	float radius = length(delta) / max(u_shadow_r, 0.001);
	float speed = u_flight.y * smoothstep(1.05, 2.45, radius);
	if (speed < 0.002) {
		return scene;
	}
	vec2 direction = (delta - 0.15 * vec2(-delta.y, delta.x)) / vec2(u_aspect, 1.0);
	vec3 light = vec3(0.0);
	float bias = eh_hash12(floor(uv * u_res_y * vec2(u_aspect, 1.0)));
	for (int i = 0; i < 12; i++) {
		float t = (float(i) + bias) / 12.0;
		vec2 tap = uv - direction * (0.12 * speed * t);
		light += textureLod(bh_tex, tap, 0.0).rgb * (1.5 - t);
	}
	vec3 gas = wind_at(delta, radius);
	return mix(scene, light / 12.0, 0.64 * speed) + gas * (0.26 * speed);
}

// Log radius turns forward travel into an accelerating expansion. Each
// angular cell contains one tapered streak with an independent depth phase.
float meteor_layer(float turns, float depth, float count, float radius_px, float speed) {
	float cell = turns * count;
	vec2 seed = eh_hash22(vec2(mod(floor(cell), count), count));
	float phase = fract(depth * 0.36 - u_travel * speed + seed.y);
	float width = max(0.024, 1.12 * count / (EH_TAU * max(radius_px, 1.0)));
	float across = (fract(cell) - 0.2 - 0.6 * seed.x) / width;
	float along = (phase - 0.68) * mix(5.0, 14.0, seed.x);
	along *= along > 0.0 ? 5.0 : 1.0;
	return exp(-across * across - along * along) * (0.024 / width) * (0.16 + seed.y * seed.y);
}

// Curved light fronts recede along the throat. Their apparent separation
// grows towards the camera. Faint longitudinal caustics link adjacent folds.
vec3 caustics(float turns, float depth, float warp, float pixel_radius, vec3 tint) {
	float wave = depth * 1.34 - u_travel * 0.245;
	float fold = wave + 0.095 * sin(turns * EH_TAU * 3.0 + depth * 2.1) + warp * 0.12;
	float d = abs(fract(fold) - 0.5);
	float width = clamp(1.4 / max(pixel_radius, 1.0), 0.003, 0.08);
	float filament = exp(-d * d / (width * width)) * 0.005 / width;
	float haze = exp(-d * 18.0);
	float arc = textureLod(noise_tex, vec2(turns * 3.0, floor(fold) * 0.27), 1.0).r;
	float gleam = smoothstep(0.46, 0.79, arc) * (1.0 - smoothstep(0.36, 0.5, d));
	return tint * (filament * 0.85 + haze * 0.095) * gleam * gleam;
}

vec3 tunnel(vec2 p) {
	float r = length(p);
	float depth = log(max(r, 0.006));
	float turns = atan(p.y, p.x + 1e-7) / EH_TAU;
	float helix = turns + depth * 0.11 - u_travel * 0.012;
	float flow = depth * 0.14 - u_travel * 0.046;
	float lod = clamp(log2(460.0 / max(r * u_res_y, 1.0)), 0.0, 6.0);
	float warp = textureLod(noise_tex, vec2(helix * 2.0, flow), lod).r - 0.5;
	float strand = helix + warp * 0.045;
	float cloud = textureLod(noise_tex, vec2(strand * 4.0, flow * 1.6), lod).r;
	float silk = textureLod(noise_tex, vec2(strand * 13.0, flow * 0.6), lod + 0.5).r;
	float fold = sin(EH_TAU * (strand * 3.0 + 0.16 * cloud));
	float veil = 0.5 + 0.5 * fold;
	float thread = smoothstep(0.53, 0.78, silk);
	float dust = textureLod(noise_tex, vec2(4.0 * strand, flow * 1.3), lod).b;
	float density = pow(cloud, 3.5) * (0.03 + 2.1 * veil * veil) * (0.06 + 2.2 * thread);
	density *= 0.25 + 2.0 * dust * dust;

	vec3 ember = mix(vec3(1.0, 0.21, 0.032), vec3(0.17, 0.055, 0.94), smoothstep(0.08, 0.48, u_hue));
	vec3 ice = mix(vec3(1.0, 0.68, 0.32), vec3(0.08, 0.76, 1.0), smoothstep(0.38, 0.85, u_hue));
	vec3 col = mix(ember, ice, smoothstep(0.42, 0.85, silk)) * density;
	col += vec3(0.014, 0.05, 0.18) * (1.0 - veil) * cloud * cloud;
	float a = turns + depth * 0.024 - 0.004 * u_travel;
	float sparks = meteor_layer(a, depth, 171.0, r * u_res_y, 0.083);
	sparks += meteor_layer(a + 0.037 * depth, depth, 389.0, r * u_res_y, 0.143);
	col += mix(ice, vec3(1.0), 0.54) * sparks * 4.2;
	col += caustics(helix, depth, warp, r * u_res_y, mix(ice, vec3(1.0), 0.35));
	col *= smoothstep(0.025, 0.16, r);

	// A dark pupil contracts to a hot point as the last light catches up.
	float pupil = mix(0.095, 0.003, smoothstep(0.0, 0.86, u_hue));
	float dist = abs(r - pupil);
	col *= smoothstep(pupil * 0.78, pupil, r);
	col += ice * (0.3 + veil) * (exp(-dist * 260.0) + 0.32 * exp(-dist * 30.0));
	col += vec3(0.72, 0.88, 1.0) * u_hue * (exp(-r * 13.0) + 1.7 * exp(-r * 65.0));
	return col;
}

// As the bridge closes, the vertical extent collapses before the
// horizontal extent. A final diffraction line follows the shrinking image.
vec3 crossing(vec2 p) {
	float close_y = smoothstep(0.0, 0.66, u_collapse);
	float close_x = smoothstep(0.28, 0.89, u_collapse);
	vec2 aperture = vec2(1.0 - close_x, 1.0 - close_y);
	vec2 q = p / max(aperture, vec2(0.003));
	float inside = 1.0 - smoothstep(0.82, 1.2, length(q) * close_y);
	vec3 color = vec3(0.0);
	if (inside > 0.0 && close_y < 1.0) {
		color = tunnel(q) * inside * (1.0 - smoothstep(0.6, 1.0, close_y));
	}
	float ridge = exp(-abs(p.y) * 430.0) + 0.13 * exp(-abs(p.y) * 52.0);
	float diffraction = ridge * exp(-abs(p.x) * (3.5 + close_x * 14.0));
	float point = exp(-length(p) * (25.0 + 96.0 * close_x));
	color += vec3(0.46, 0.8, 1.0) * (diffraction + 3.0 * point) * close_y * (1.0 - close_x) * 4.0;
	return color;
}

void fragment() {
	vec2 c = vec2(0.5);
	vec2 p = (UV - c) * vec2(u_aspect, 1.0);
	float r = length(p);
	vec3 col = vec3(0.0);
	float fg_a = 0.0;

	if (u_bh_mix > 0.001 && u_tunnel < 1.0) {
		fg_a = texture(bh_tex, UV).a * u_bh_mix * (1.0 - u_streak);
		vec3 b;
		if (u_streak > 0.002) {
			// radial zoom smear towards the dive point: bright features stretch outward
			b = vec3(0.0);
			// Stratify the taps per pixel so the photon ring smears continuously
			// instead of leaving a stack of concentric copies in the dive.
			float offset = eh_hash12(floor(FRAGCOORD.xy));
			for (int i = 0; i < 18; i++) {
				float s = 1.0 - u_streak * 0.42 * ((float(i) + offset) / 18.0);
				b += texture(bh_tex, u_bh_uv + (UV - u_bh_uv) * s).rgb;
			}
			b /= 18.0;
		} else {
			b = texture(bh_tex, UV).rgb;
			if (u_flight.y > 0.002) {
				b = observer_light(UV, b);
			}
		}
		col += b * u_bh_mix;
	}

	if (u_encounter > 0.0 && u_encounter < 1.0) {
		vec2 offset = (UV - u_bh_uv) * vec2(u_aspect, 1.0);
		col += encounter(offset / max(u_shadow_r, 0.001), fg_a);
	}

	if (u_tunnel > 0.001) {
		// Expand through the shadow first. The outer disk lingers until
		// the advancing throat reaches the edges of the frame.
		float progress = smoothstep(0.0, 1.0, u_tunnel);
		float reach = mix(-0.18, length(vec2(u_aspect, 1.0)) * 0.5 + 0.18, progress);
		float opening = 1.0 - smoothstep(reach - 0.18, reach + 0.18, r);
		col = mix(col, crossing(p), opening);
	}

	if (u_uni_mix > 0.001) {
		vec2 uv = UV;
		float inside = 1.0;
		float rim = 0.0;
		if (u_aperture < 1.9) {
			float R = max(u_aperture, 1e-3);
			inside = 1.0 - smoothstep(R * 0.93, R, r);
			float k = clamp(r / R, 0.0, 1.0);
			// the wormhole mouth refracts the universe behind it like a fisheye
			uv = c + (UV - c) * mix(0.42, 1.0, k * k);
			rim = exp(-pow((r - R) / (0.012 + R * 0.05), 2.0));
		}
		if (u_implode > 0.001) {
			float k = u_implode;
			float pull = 1.0 + k * k * 6.0 / (r * 3.0 + 0.25);
			float sw = k * k * 2.6 / (r * 5.0 + 0.3);
			vec2 q = (UV - c) * pull;
			q = mat2(vec2(cos(sw), sin(sw)), vec2(-sin(sw), cos(sw))) * q;
			uv = c + q;
		}
		vec3 u = texture(uni_tex, uv).rgb;
		if (u_implode > 0.001) {
			u *= 1.0 - smoothstep(0.05, 0.9, u_implode) * smoothstep(0.02, 0.5, r);
			u += vec3(0.8, 0.88, 1.0) * exp(-r * 18.0) * u_implode * 3.0;
		}
		col = mix(col, u, inside * u_uni_mix);
		col += mix(vec3(1.0, 0.8, 0.6), vec3(0.6, 0.78, 1.0), u_hue) * rim * 1.3 * u_uni_mix;
	}

	COLOR = vec4(col, fg_a * (1.0 - u_uni_mix));
}
