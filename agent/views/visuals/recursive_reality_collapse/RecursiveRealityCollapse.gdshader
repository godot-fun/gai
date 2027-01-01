shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"
#include "Projection.gdshaderinc"
#include "Signals.gdshaderinc"
#include "Singularity.gdshaderinc"

vec3 pane_tint(Pane pane, float angle) {
	vec4 memory = states[pane.slot];
	vec3 hue = spectrum_at(angle, pane.layer, memory.x, memory.z, memory.w);
	vec4 event = tracks[pane.slot * 3];
	int kind = int(abs(event.x));
	if (kind == 1 || kind == 2) {
		hue = mix(hue, kind == 1 ? aqua.rgb : indigo.rgb, 0.31 * event.w);
	} else if (kind == 3 || kind == 5) {
		hue = mix(hue, amber.rgb, 0.36 * event.w);
	}
	if (layers[pane.slot].y > 0.0) {
		for (int n = 0; n < 3; n++) {
			vec4 crack = tracks[pane.slot * 3 + n];
			if (crack.x == 7.0) {
				vec2 direction = vec2(cos(crack.z), sin(crack.z));
				float near = max(0.0, dot(normalize(pane.pos + vec2(0.0001)), direction));
				float heat = 0.11 + 0.09 * motion.z + 0.79 * sq(near);
				hue = mix(hue, fault_color.rgb, crack.w * heat);
				break;
			}
		}
	}
	return hue;
}

float release(Pane face) {
	return exp2(-sq((face.layer - stage.z - 0.51) * 2.75)) * smoothstep(0.11, 0.21, motion.w);
}

// Resolve the whole reflected window in one texture lookup. At the edge
// take an extra sample from the back face, split into three wavelengths.
vec3 reflection(Pane pane, float ledge, SignalLight signal_data) {
	vec2 inset = vec2(0.078 / pane.aspect, 0.078) * stage.x;
	vec2 uv = pane.pos * 0.5 / (1.0 - inset) + 0.5;
	float footprint = sqrt(extent.x * extent.y / pane.aspect);
	float haze = smoothstep(1.0, 10.0, pane.layer);
	float lod = max(0.0, log2(0.48 * footprint / pane.size) - 0.24) + 0.85 * haze + 1.7 * signal_data.frost;
	float bend = (1.0 - smoothstep(0.0, 0.18, ledge)) * stage.x;
	vec2 offset = pane.pos * bend * (0.019 + 0.013 * motion.x);
	vec2 lens = clamp(uv - 0.13 * offset + signal_data.refract_uv, 0.001, 0.999);
	if (pane.slot == 1 && stage.x < 1.0) {
		float ridge = exp2(-180.0 * sq(separation(pane.pos))) * sin(PI * stage.x);
		lens += vec2(0.014, -0.011) * ridge;
		offset += vec2(0.046, -0.035) * ridge;
		bend = max(bend, ridge);
		// Keep the UI copy identifiable without doubling sharp body text.
		lod = max(lod, 0.77 * sin(PI * stage.x));
	}
	vec3 scene = textureLod(ui, lens, lod).rgb;
	if (bend > 0.001) {
		vec2 delta = offset * (0.072 + 0.064 * motion.x);
		scene.r = textureLod(ui, lens + delta, lod).r;
		scene.b = textureLod(ui, lens - delta, lod).b;
		if (timing.w > 0.20) {
			vec2 rear = lens - 0.54 * facets[pane.slot].xy - 0.67 * offset;
			vec3 ghost = textureLod(ui, rear, lod + 0.74).rgb;
			scene = mix(scene, ghost, 0.22 * bend * timing.w);
		}
	}
	return mix(scene, mix(paper.rgb, indigo.rgb, 0.16), 0.39 * haze);
}

vec3 glass(Pane pane, Pane child, float inner, float angle) {
	float layer = pane.layer;
	vec4 memory = states[pane.slot];
	float depth = smoothstep(0.0, 10.0, layer);
	vec3 tint = pane_tint(pane, angle);
	float beat = layers[pane.slot].x;
	float melt = release(pane);
	SignalLight ray = signal_light(pane, tint);
	float outside = -pane.gap;
	float across = outside / max(outside + inner, 0.01);
	float ledge = outside / pane.size;
	float side = smoothstep(-0.78, 0.78, (abs(pane.pos.y) - abs(pane.pos.x)) * pane.size);
	float along = mix(pane.pos.y * sign(pane.pos.x), -pane.pos.x * sign(pane.pos.y), side);
	float turning = angle - 0.65 * memory.x - 0.75 * layer;
	float shine = 0.5 + 0.5 * sin(turning * 2.0 + along * 1.8);
	float glint = pow(shine, 14.0);
	float grazing = 0.58 + 0.42 * cos(3.0 * turning + 2.1 * along);
	float bevel = 1.0 - smoothstep(0.072, 0.080 + 1.2 / pane.size, ledge);
	float cut = 0.5 + 0.5 * cos(13.0 * ledge + 1.55 * along + layer);
	float path = ledge * 1.75 + 0.55 * along - 0.48 * sin(turning + layer);
	float reflection_line = exp2(-58.0 * sq(path - 0.44));
	float sheet = smoothstep(0.12, 0.13 + 1.0 / pane.size, path) * (1.0 - smoothstep(0.13, 0.62, path));
	float film = 0.5 + 0.5 * cos(42.0 * path + 3.0 * turning);
	float slope = mix(0.34, 1.0, shine) * mix(0.49, 1.0, cut);

	vec3 print_color = reflection(pane, ledge, ray);
	vec2 slope_dir = facets[pane.slot].xy * vec2(pane.aspect, 1.0);
	vec3 normal = normalize(vec3(slope_dir, 0.079));
	vec3 sight = normalize(vec3(pane.pos * 0.47, 1.0));
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(normal, sight), 0.0, 1.0), 5.0);
	vec3 dark = mix(paper.rgb * 0.16, indigo.rgb, 0.065);
	vec3 light = mix(paper.rgb, tint, 0.20);
	vec3 backing = night ? dark : mix(light, dark, 0.14 + 0.77 * sqrt(depth));
	float silver = (night ? 0.96 : 0.62) - 0.35 * depth;
	vec3 color = mix(backing, print_color, silver * (1.0 - 0.43 * across));
	float glass_light = 0.032 + 0.14 * slope + 0.17 * beat + 0.05 * memory.z + 0.55 * fresnel;
	color = mix(color, tint, glass_light * (1.0 - 0.48 * across));
	float shade = exp2(-inner * 14.0 / pane.size);
	color *= 1.0 - (night ? 0.85 : 0.48) * shade;
	color += tint * exp2(-across * 6.2) * (0.08 + 0.21 * shine);
	vec3 iridescence = mix(tint, mix(indigo.rgb, amber.rgb, film), 0.32);
	float glaze = 0.18 * sheet + 0.17 * reflection_line + 0.13 * glint;
	color += iridescence * glaze * grazing * (1.0 - 0.62 * across);

	// The adjacent mirror casts a second, inverted strip of UI into this
	// plate and focuses a moving caustic along its inner shoulder.
	float bounce = exp2(-14.0 * inner / pane.size);
	if (timing.w > 0.24 && bounce > 0.013 && pane.slot + 1 < plane_count) {
		vec2 border = clamp(child.pos, vec2(-1.0), vec2(1.0));
		vec2 mirrored = 2.0 * border - child.pos;
		vec2 reflected = clamp(0.5 - 0.49 * mirrored + slope_dir, 0.0, 1.0);
		vec3 neighbor = textureLod(ui, reflected, max(0.7, log2(extent.y / pane.size))).rgb;
		vec3 spill = pane_tint(child, angle);
		float caustic_edge = exp2(-sq(23.0 * inner / pane.size - 1.2 + 0.9 * sin(5.0 * turning + along)));
		color += (neighbor * bounce * 0.31 + spill * caustic_edge * 0.25) * grazing * timing.w;
	}

	// A broad polished bevel, a silvered back edge and a moving caustic.
	float thickness = max(1.0, pane.size * 0.076 * stage.x);
	float t = outside / thickness;
	float facet = (0.20 + 0.80 * cut) * (0.32 + 0.68 * grazing);
	float caustic = exp2(-68.0 * sq(t - 0.51 + 0.27 * sin(2.8 * along + turning)));
	float ribs = line(outside - thickness, 0.45) + 0.42 * line(outside - thickness * 0.72, 0.34);
	vec3 flank = mix(backing, tint, 0.16 + 0.61 * facet) * (0.34 + 0.66 * slope);
	flank += tint * (caustic * facet * 0.61 + 0.14 * glint);
	color = mix(color, flank, bevel * 0.88);
	color += mix(tint, vec3(1.0), 0.32) * ribs * (grazing * 0.53 + 0.09);
	float internal_line = line(pane.rear + thickness * 0.68, 0.53);
	color += tint * (0.18 + 0.5 * glint) * internal_line;
	color = mix(color, mix(paper.rgb, indigo.rgb, 0.09), 0.91 * ray.split);
	color += ray.color + mix(tint, vec3(1.0), 0.48) * (melt * 0.25 + ray.frost * 0.20);
	if (pane.slot == 1 && stage.x < 1.0) {
		float offset = separation(pane.pos);
		float band = exp2(-94.0 * sq(offset)) + 0.58 * exp2(-710.0 * sq(offset - 0.083));
		float caustics = line(offset * pane.size, 0.62) + 0.34 * line((offset - 0.031) * pane.size, 0.38);
		vec3 iridescent = spectrum(4.3 * pane.pos.y + 0.39, 0.0);
		float roll = sin(PI * stage.x);
		float shadow = exp2(-180.0 * sq(offset - 0.10));
		float interference = 0.5 + 0.5 * cos(84.0 * offset + 2.3 * pane.pos.y);
		color *= 1.0 - 0.38 * shadow * roll;
		float glare = roll * ((0.29 + 0.15 * interference) * band + 0.76 * caustics);
		color += (night ? mix(iridescent, vec3(1.0), 0.57) : iridescent - vec3(1.0)) * glare;
	}
	float coated = smoothstep(0.0, 0.72, stage.x);
	return mix(print_color, color, 0.40 + 0.60 * coated);
}

// Both sides of the same boundary use the same light source.
vec3 edge_light(Pane pane, float angle) {
	float layer = pane.layer;
	vec3 tint = pane_tint(pane, angle);
	float a = angle + layer * 0.77 + states[pane.slot].x * 0.76;
	float grazing = 0.5 + 0.5 * sin(a * 3.0);
	float hot = pow(grazing, 12.0);
	float gain = 0.29 + 0.47 * grazing + 1.22 * hot + 0.56 * layers[pane.slot].x + 0.94 * release(pane);
	gain *= 0.78 + 0.38 * states[pane.slot].y;
	float d = abs(pane.gap);
	float soft = exp2(-d * 16.0 / max(4.0, pane.size));
	float near = exp2(-d * 1.08);
	float rim = line(d, 0.46 + 0.0013 * pane.size);
	vec3 core = mix(tint, vec3(1.0), 0.23 + 0.60 * hot);
	vec3 light = core * rim + tint * (0.28 * near + 0.34 * soft);
	// A corner catches the light briefly as the polished edge turns.
	vec2 corner = abs((abs(pane.pos) - 0.972) * vec2(pane.aspect, 1.0)) * pane.size;
	float focus_light = exp2(-0.17 * (corner.x + corner.y));
	light += core * focus_light * hot * smoothstep(33.0, 103.0, pane.size);
	if (d < 0.13 * pane.size && layers[pane.slot].x > 0.0) {
		light += running_light(pane) * (0.81 * near + 0.35 * soft);
	}
	// The exposed cut lies between the silhouettes of the two surfaces.
	float behind = line(pane.rear, 0.64);
	float wall = smoothstep(-0.35, 0.86, pane.gap) * (1.0 - smoothstep(-0.76, 0.46, pane.rear));
	float fringe = pane.gap / max(pane.gap - pane.rear, 0.01);
	float facet = sin(11.0 * fringe + 4.0 * a);
	vec3 side = mix(tint, mix(amber.rgb, indigo.rgb, grazing), 0.29 + 0.15 * facet);
	if (night) {
		light += side * wall * (0.42 + 0.19 * facet + 0.25 * hot) + core * behind * 0.37;
	} else {
		light -= (vec3(1.0) - side) * (wall * (0.47 + 0.17 * facet) + 0.32 * behind);
	}
	return light * gain * smoothstep(0.4, 5.5, pane.size);
}

vec3 outside(Pane pane, vec3 original, float angle) {
	float d = max(0.0, min(pane.gap, pane.rear)) / max(radius, 1.0);
	float shade = (night ? 0.49 : 0.34) * exp2(-d * (night ? 8.0 : 15.0));
	vec3 env = original * (1.0 - shade);
	env += pane_tint(pane, angle) * exp2(-d * 4.1) * (night ? 0.096 : 0.035);
	return env;
}

vec3 tunnel(vec2 p, vec3 original, float angle) {
	// Once a pane has fallen past the collapse front it no longer occludes
	// its successor. A new full-window sheet can exceed the usual radius.
	int hit = first;
	float r = length(p);
	for (int i = first + 1; i < plane_count; i++) {
		if (i > 1 && planes[3 * i].w * 2.22 < r) {
			break;
		}
		Pane candidate = intersect_pane(i, p);
		if (candidate.gap <= 0.0) {
			hit = i;
		}
	}
	Pane face = intersect_pane(hit, p);
	bool inner = hit + 1 < plane_count;
	Pane child = intersect_pane(min(hit + 1, plane_count - 1), p);
	float distance_inside = inner ? max(0.0, child.gap) : max(r, 0.1);
	vec3 color;
	if (face.gap <= 0.0) {
		color = glass(face, child, distance_inside, angle);
	} else {
		color = outside(face, original, angle);
	}
	color += edge_light(face, angle);
	if (hit == first && face.opacity < 1.0) {
		vec3 floor_color = inner ? outside(child, original, angle) : original;
		color = mix(floor_color, color, face.opacity);
	}
	if (inner) {
		color += edge_light(child, angle) * child.opacity;
	}
	return color;
}

// Light caught in grazing fragments arrives at different depths.
// Resolve the curved caustics analytically even when a filament is
// narrower than one pixel. Keep the two open ends clear of the focus.
vec3 caustics(vec2 p) {
	vec2 q = (p * orbit_bank()) / orbit_span();
	float r = max(length(q), 0.0001) / radius;
	float fade = smoothstep(0.27, 1.12, r) * (1.0 - smoothstep(1.82, 3.42, r));
	float a = atan(q.y, q.x + 0.0001);
	float arc = orbit_angle(r);
	float cross_track = sin(a - arc) * (0.29 + 0.31 * r);
	float d = abs(cross_track);
	if (d > 0.81 || fade < 0.001) {
		return vec3(0.0);
	}
	float z = r + 0.55 * phase;
	float flare = pow(max(0.0, cos(z * 3.65 - a)), 8.0);
	float beat = wave.y * exp2(-6.0 * sq(r - 3.0 + 2.48 * wave.x));
	float shine = 0.64 + 0.32 * sin(4.0 * arc - phase) + 0.54 * flare;
	float veil = exp2(-sq(d * 4.6)) * 0.11 + 0.06 * exp2(-sq(d * 2.79));
	float thread = 0.0;
	for (int i = 0; i < 5; i++) {
		// Keep the centerline at low detail, fading secondary threads in pairs.
		float j = float(i) - 2.0;
		float lod = 1.0 - smoothstep(0.9 + timing.w * 1.4, 1.7 + timing.w * 1.4, abs(j));
		if (lod <= 0.0) { continue; }
		float delta = 0.044 * sin(arc * 1.94 + phase * 0.76 + j * 0.61);
		float s = abs(cross_track + j * (0.054 + delta) + 0.027 * sin(3.96 * r + phase + j));
		float crest = max(0.0, sin(r * (5.3 + j * 0.81) + 2.12 * phase + 2.37 * j - a));
		float width = max(0.7, radius * 0.003);
		float highlight = line(s * radius, 0.37 * width) + 0.20 * exp2(-0.24 * s * radius);
		thread += (0.067 + 0.46 * crest * crest) * highlight * lod;
		veil += exp2(-s * 28.0) * (0.046 + 0.056 * crest) * lod;
	}
	vec3 tint = spectrum(a, 1.55 * r);
	vec3 glint = mix(tint, vec3(1.0), night ? 0.42 : 0.14);
	vec3 light = veil * tint + thread * glint;
	float gain = (0.25 + 0.74 * stage.w + 0.87 * beat) * shine * fade * stage.y;
	return gain * (night ? light : -0.59 * (vec3(1.06 * (veil + thread)) - light));
}

void fragment() {
	vec2 point = UV * extent;
	vec2 p = point - focus;
	float r = length(p);
	float c = motion.w;
	bool has_pane = first >= 0 && first < plane_count && radius > 0.0;
	bool lifting = stage.x < 1.0;
	bool in_field = has_pane && (lifting || r <= radius * 4.2);
	if (!in_field && !lifting && c < 0.41) {
		discard;
	}
	vec4 base = protected_ui(SCREEN_UV);
	float mask = free_space(point, SCREEN_UV, base);
	if (mask < 0.001) {
		discard;
	}
	vec3 color = base.rgb;
	float amount = 0.0;
	if (in_field && stage.x > 0.0) {
		float angle = atan(p.y, p.x + 0.0001);
		vec3 passage = tunnel(p, base.rgb, angle) + caustics(p);
		float falloff = 1.0 - smoothstep(2.58, 4.2, r / max(radius, 1.0));
		float lift = smoothstep(0.0, 0.12, stage.x);
		amount = mix(1.0, falloff, smoothstep(0.75, 1.0, stage.x)) * lift;
		amount *= (1.0 - smoothstep(0.56, 0.68, c)) * smoothstep(1.0, 18.0, radius);
		amount *= 0.71 + 0.29 * smoothstep(0.17, 0.69, stage.w);
		color = mix(base.rgb, passage, amount);
	}
	if (c > 0.266 || (stage.y > 0.0 && r < 0.63 * min(extent.x, extent.y))) {
		color = convergence(color, p, SCREEN_UV, amount * stage.y);
	}
	color = frame_echo(UV, color);
	COLOR = vec4(color, mask * COLOR.a);
}
