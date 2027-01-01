shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"
#include "Projection.gdshaderinc"

uniform float visible_count;

varying flat vec3 tint;
varying flat vec4 shard; // family, opacity, two seed values
varying flat vec4 polish; // key, specular, spin, circle of confusion
varying flat vec2 flight; // optical depth, age
varying vec2 point;

// One static batch. The flight clock is in sheets travelled so a chip
// stays on its own moving pane when slots roll over, even after a resize.
vec4 noise4(float id) {
	vec4 v = fract((id + 1.0) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	v += dot(v, v.wzxy + 33.33);
	return fract((v.xxyz + v.yzzw) * v.zywx);
}

mat2 spin_by(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec4 h = noise4(id);
	vec4 k = noise4(id + 431.0);
	vec2 uv = UV * 2.0 - 1.0;
	bool chip = id < 84.0;
	bool caption = id >= 84.0 && id < 156.0;
	bool broad = id < 13.0;
	float c = motion.w;
	float pull = smoothstep(0.098 + k.z * 0.082, 0.54 + h.z * 0.143, c);
	float vortex = -pull * pull * (2.32 + h.w * 1.71);
	float field = timing.z;
	float surge = 1.0 - pull;
	float alpha = 0.0;
	float depth = -1.0;
	float age = 0.0;
	vec2 center = vec2(0.0);
	vec2 tangent = vec2(1.0, 0.0);
	vec2 local = vec2(0.0);
	float tint_angle = h.z * TAU;
	float flare = 0.5 + 0.5 * sin(phase * (1.8 + 1.4 * k.w) + 40.0 * h.w);
	polish = vec4(0.0);
	if (chip && plane_count > 1 && first >= 0) {
		float rate = 0.36 + 0.21 * h.y;
		age = fract(k.x + timing.y * rate);
		float birth = timing.y - age / rate;
		int origin = int(floor(timing.y) - floor(birth)) + (broad || h.z < 0.7 ? 1 : 2);
		origin = min(origin, plane_count - 1);
		vec2 axis = vec2(1.0, 0.0) * spin_by(floor(h.x * 4.0) * 1.57079633);
		vec2 along = vec2(-axis.y, axis.x);
		vec2 site = axis * 0.983 + along * (1.80 * h.w - 0.9);
		vec2 root = on_glass(origin, site);
		vec2 rail = normalize(on_glass(origin, site + 0.05 * along) - root);
		vec2 outward = vec2(rail.y, -rail.x);
		float t = max(0.0, age - 0.116) / 0.884;
		float throw_speed = 2.3 + 2.5 * k.y + (broad ? 1.13 : 0.0);
		float gravity = smoothstep(0.27, 1.0, t);
		// Initial normal impulse plus tangential momentum. Angular velocity
		// rises as the radius contracts. Vary the near/far crossing per chip.
		vec2 velocity = throw_speed * outward + rail * (2.3 * k.w - 0.64);
		vec2 path = root + velocity * field * t * exp(-0.65 * t);
		float angle = 0.38 * t + 2.7 * t * t - 0.56 * log(max(0.05, 1.0 - gravity));
		center = spin_by(angle) * path * (1.0 - gravity);
		float source = planes[origin * 3 + 2].w;
		depth = source - 0.05 - sin(t * PI) * (broad ? 4.5 : 1.4 + 2.2 * k.x) + 7.4 * t * t * t;
		depth = mix(depth, 6.0, pull);
		float arc = atan(rail.y, rail.x) + angle;
		float tumbling = smoothstep(0.0, 0.25, t);
		tint_angle = arc + vortex;
		float spin = (k.z * 2.4 + t * (2.6 + 3.4 * k.w)) * tumbling + vortex;
		float yaw = (k.x * PI + t * (2.1 + 2.7 * h.w)) * tumbling;
		float span = field * (broad ? 0.104 + 0.20 * h.z : 0.024 + 0.097 * h.z * h.z);
		span *= (0.63 + (broad ? 1.83 : 0.61) * sin(t * PI)) * (1.0 - 0.85 * gravity);
		float width = 0.20 + 0.44 * k.y;
		vec3 u = vec3(cos(yaw), 0.0, sin(yaw));
		vec3 v = vec3(-sin(yaw) * sin(spin), cos(spin), cos(yaw) * sin(spin));
		vec3 normal = cross(u, v);
		float key = dot(normal, normalize(vec3(-0.6, 0.44, 0.72)));
		float blur = broad ? 1.0 - smoothstep(-2.31, -0.55, depth) : 0.0;
		polish = vec4(0.5 + 0.5 * key, pow(abs(key), 13.0), sin(spin), blur);
		vec3 tile = span * (u * uv.x + v * uv.y * width);
		local = spin_by(tint_angle + 1.2 * t) * tile.xy / (1.0 + tile.z / max(1.0, field * 3.0));
		alpha = smoothstep(0.0, 0.057, age) * (1.0 - smoothstep(0.78, 0.96, age));
		alpha *= (0.58 + 0.36 * flare) * smoothstep(0.0, 0.13, abs(normal.z));
		alpha *= smoothstep(0.28, 1.28, timing.x - 0.24 * k.z) * (0.63 + 0.42 * stage.w);
	} else if (caption) {
		// A moving threshold breaks the glyphs into a matching stream of dust.
		int slot = id < 120.0 ? 0 : 2;
		vec4 inscription = captions[slot];
		vec4 baseline = captions[slot + 1];
		float offset = h.w * 2.0 - 1.0;
		age = clamp((inscription.z - 0.52 - h.w * 0.20) * 3.48, 0.0, 1.0);
		vec2 start = inscription.xy + baseline.xy * offset - focus;
		start.y += (h.y - 0.5) * 11.0;
		center = spin_by(age * (0.45 + k.w * 0.42)) * start * (1.0 - 0.53 * age * age);
		tangent = normalize(vec2(-start.y, start.x) - start * age + vec2(0.0001));
		alpha = inscription.w * sin(PI * age) * (0.71 + 0.55 * h.z);
		local = mat2(tangent, vec2(-tangent.y, tangent.x)) * uv * vec2(3.6 + 7.3 * age, 2.4);
		tint_angle = offset + 0.36 * phase;
	} else if (!chip) {
		float t = fract(k.x + phase * 0.106 * (0.64 + 0.97 * h.y));
		float r = (1.0 - t) * (3.62 - 0.92 * t);
		float offset = (k.z - 0.5) * (0.13 + 0.91 * h.w * h.w);
		float arc = orbit_angle(r) + offset + step(0.5, h.x) * PI;
		bool drifting = k.y > 0.59;
		if (drifting) {
			arc = h.x * TAU + t * (2.62 + k.y * 1.6) + phase * 0.057;
		}
		float wavelet = wave.y * exp2(-9.0 * sq(t - wave.x));
		vec2 radial = vec2(cos(arc), sin(arc));
		vec2 span = orbit_span();
		span.y += (h.y - 0.5) * (drifting ? 0.35 : 0.047);
		vec2 drift = vec2(-radial.y, radial.x) * (drifting ? r : 1.48);
		tangent = spin_by(vortex) * orbit_bank() * normalize((drift - radial) * span);
		center = orbit_bank() * (radial * r * span) * field;
		float scale = field * (0.53 + 0.32 * r);
		float length_px = (1.7 + 3.8 * h.z * h.z) * clamp(scale * 0.004, 0.66, 2.3);
		float streak = 1.0 + sq(k.w) * (0.62 + motion.x * 1.6 + wavelet * 3.5 + 6.3 * sin(PI * pull));
		local = length_px * (tangent * uv.x * streak + vec2(-tangent.y, tangent.x) * uv.y);
		tint_angle = arc;
		alpha = smoothstep(0.0, 0.26, t) * (1.0 - smoothstep(0.64, 0.99, t));
		alpha *= (0.15 + 0.68 * sq(flare) + 0.34 * wavelet) * (0.29 + 0.85 * stage.w) * smoothstep(0.23, 1.02, timing.x);
	}
	point = focus + spin_by(vortex) * center * surge + local * (1.0 - 0.83 * pull);
	alpha *= (1.0 - smoothstep(0.72, 0.99, pull)) * smoothstep(3.0, 30.0, field);
	if (c > 0.267) {
		float gem = gem_radius(c);
		alpha *= smoothstep(0.77 * gem, 1.19 * gem + 0.01, length(point - focus));
	}
	// The final group fades before dropping out of the draw call.
	alpha *= smoothstep(0.0, 65.0, visible_count - id);
	tint = spectrum(tint_angle, 2.4 * h.z);
	shard = vec4(float(chip), alpha, h.z, k.y);
	flight = vec2(depth, age);
	VERTEX = point;
}

vec4 splinter(vec2 p, vec2 uv) {
	// Four cuts leave a sliver of the captured window on each chip.
	float a = max(p.y + (0.41 + 0.53 * shard.z) * p.x, -p.y - 0.4 * shard.w * p.x) - 0.52;
	float b = max(-p.x + (0.33 + 0.24 * shard.w) * p.y, p.x - (0.09 + 0.31 * shard.z) * p.y) - 0.71;
	float d = max(a, b);
	float px = max(fwidth(d), 0.001);
	float soften = 0.17 * polish.w;
	float opacity = 1.0 - smoothstep(-px - soften, soften, d);
	float growth = smoothstep(0.082, 0.155, flight.y);
	float rim = exp2(-1.8 * abs((d + 0.95 * px) / (px + soften))) * (1.0 - 0.61 * polish.w);
	float cut = p.y + (0.31 + 0.55 * shard.z) * p.x - 0.19;
	float facet = smoothstep(-px - soften, px + soften, cut);
	vec2 tilt = vec2(shard.z - 0.5, polish.z) * 0.071;
	vec2 pos = clamp(uv + tilt * (facet - 0.47) + 0.055 * p, 0.0, 1.0);
	vec3 reflection = textureLod(ui, pos, 0.85 + 3.7 * polish.w).rgb;
	if (timing.w > 0.52 && polish.w < 0.36) {
		reflection.r = textureLod(ui, pos + tilt * 0.09, 0.93).r;
		reflection.b = textureLod(ui, pos - tilt * 0.09, 0.93).b;
	}
	vec3 body = mix(reflection, tint, 0.12 + 0.27 * polish.x + 0.19 * facet);
	float fire = polish.y + rim * (0.56 + 0.62 * polish.x);
	fire += exp2(-2.4 * abs(cut) / px) * (0.12 + 0.28 * polish.y);
	float film = exp2(-31.0 * sq(p.x + 0.95 * p.y - 0.45 * polish.z));
	body += (night ? tint : tint * -0.52) * 0.49 * film * polish.x;
	body += (night ? mix(tint, vec3(1.0), 0.52) : tint * -0.45) * fire;
	body = mix(body, 0.40 * tint + 0.32 * reflection, 0.63 * polish.w);
	// Hairline fractures are drawn in the tangent plane before the chip lifts.
	float split = abs(cut + 0.14 * abs(fract(p.x * 4.0) - 0.5));
	float crack = exp2(-split / px) + 0.55 * exp2(-abs(d) / px * 1.8);
	crack *= (1.0 - smoothstep(0.11, 0.17, flight.y)) * (1.0 - smoothstep(0.53, 0.88, length(p)));
	opacity *= growth * (0.61 + rim * 0.43 + 0.15 * facet) * (1.0 - 0.49 * polish.w);
	body = mix(body, night ? mix(tint, vec3(1.0), 0.58) : tint, 1.0 - growth);
	return vec4(body, max(opacity, crack));
}

// A broad bevel hides a chip passing behind it. The rest of the slab
// transmits a little less light on each crossing on the way to the pupil.
float transmission(vec2 p, float depth) {
	float visible = 1.0;
	float r = length(p);
	if (first >= 0 && depth > -0.92) {
		for (int i = first; i < min(plane_count, 9); i++) {
			float z = depth - planes[3 * i + 2].w;
			if (z <= 0.0 || (i > 1 && planes[3 * i].w * 2.22 < r)) { break; }
			Pane pane = intersect_pane(i, p);
			float bevel = 1.0 - smoothstep(0.065, 0.093, -pane.gap / max(1.0, pane.size));
			float slab = 1.0 - smoothstep(-0.81, 0.91, min(pane.gap, pane.rear));
			visible *= 1.0 - pane.opacity * slab * (0.23 + 0.77 * bevel) * smoothstep(0.0, 0.13, z);
		}
	}
	return visible;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 fragment_color;
	if (shard.x > 0.5) {
		fragment_color = splinter(p, SCREEN_UV);
		fragment_color.a *= transmission(point - focus, flight.x);
	} else {
		float d = dot(p, p);
		float spark = exp2(-24.0 * d) + 0.14 * exp2(-5.5 * d);
		fragment_color = vec4(night ? mix(tint, vec3(1.0), 0.62) : tint, spark * (night ? 1.72 : 0.86));
	}
	float opacity = fragment_color.a * shard.y * COLOR.a;
	if (opacity < 0.006) {
		discard;
	}
	float mask = free_space(point, SCREEN_UV, protected_ui(SCREEN_UV));
	COLOR = vec4(fragment_color.rgb, min(1.0, opacity) * mask);
}
