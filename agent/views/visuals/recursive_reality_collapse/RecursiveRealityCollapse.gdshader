shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"

// MirrorStack.COUNT × three inverse rows. Their w components carry
// the half-height, aspect ratio and continuous depth of each pane.
uniform vec4 planes[48];
uniform int plane_count;

struct Pane {
	vec2 pos;
	float gap;
	float size;
	float aspect;
	float layer;
};

float line(float d, float width) {
	return 1.0 - smoothstep(max(0.0, width - 0.67), width + 0.67, abs(d));
}

Pane intersect_pane(int i, vec2 point) {
	vec4 x = planes[3 * i];
	vec4 y = planes[3 * i + 1];
	vec4 z = planes[3 * i + 2];
	vec3 ray = vec3(point, 1.0);
	float w = max(dot(ray, z.xyz), 0.01);
	vec2 p = vec2(dot(ray, x.xyz), dot(ray, y.xyz)) / w;
	vec2 edge = (abs(p) - 1.0) * vec2(y.w, 1.0);
	float gap = length(max(edge, 0.0)) + min(0.0, max(edge.x, edge.y));
	gap = max(gap, (edge.x + edge.y + 0.056) * 0.7071);
	return Pane(p, gap * x.w * w, x.w * w, y.w, z.w);
}

float pulse(float layer) {
	return wave.y * exp2(-0.39 * sq(layer + 1.4 - wave.x * 11.4));
}

// The virtual screen only needs one filtered lookup for the entire ray.
// Resolve the prismatic fringe in the narrow, sloping part of the glass.
vec3 reflection(Pane pane, float ledge, float layer) {
	vec2 inset = vec2(0.078 / pane.aspect, 0.078);
	vec2 uv = pane.pos * 0.5 / (1.0 - inset) + 0.5;
	float footprint = sqrt(extent.x * extent.y / pane.aspect);
	float lod = max(0.0, log2(0.48 * footprint / pane.size) - 0.24);
	float bend = 1.0 - smoothstep(0.0, 0.18, ledge);
	vec2 offset = pane.pos * bend * (0.021 + 0.011 * motion.x);
	vec2 lens = clamp(uv - 0.13 * offset, 0.002, 0.998);
	vec3 scene = textureLod(ui, lens, lod).rgb;
	if (bend > 0.001) {
		vec2 delta = offset * (0.07 + 0.06 * motion.x);
		scene.r = textureLod(ui, lens + delta, lod).r;
		scene.b = textureLod(ui, lens - delta, lod).b;
	}
	float haze = smoothstep(1.0, 10.0, layer);
	return mix(scene, paper.rgb, 0.02 + haze * 0.34);
}

vec3 glass(Pane pane, float inner, float layer, float angle) {
	float depth = smoothstep(0.0, 10.0, layer);
	vec3 tint = spectrum(angle, layer);
	float beat = pulse(layer);
	float outside = -pane.gap;
	float across = outside / max(outside + inner, 0.01);
	float ledge = outside / pane.size;
	float side = smoothstep(-0.78, 0.78, (abs(pane.pos.y) - abs(pane.pos.x)) * pane.size);
	float along = mix(pane.pos.y * sign(pane.pos.x), -pane.pos.x * sign(pane.pos.y), side);
	float turning = angle - 0.65 * phase - 0.75 * layer;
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

	vec3 print_color = reflection(pane, ledge, layer);
	vec3 dark = mix(paper.rgb * 0.16, indigo.rgb, 0.065);
	vec3 light = mix(paper.rgb, tint, 0.20);
	vec3 backing = night ? dark : mix(light, dark, 0.14 + 0.77 * sqrt(depth));
	float silver = (night ? 0.96 : 0.56) - 0.35 * depth;
	vec3 color = mix(backing, print_color, silver * (1.0 - 0.43 * across));
	float glass_light = 0.046 + 0.155 * slope + 0.24 * beat + 0.06 * motion.y;
	color = mix(color, tint, glass_light * (1.0 - 0.48 * across));
	float shade = exp2(-inner * 14.0 / pane.size);
	color *= 1.0 - (night ? 0.85 : 0.48) * shade;
	color += tint * exp2(-across * 6.2) * (0.08 + 0.21 * shine);
	vec3 iridescence = mix(tint, mix(indigo.rgb, amber.rgb, film), 0.32);
	float glaze = 0.18 * sheet + 0.17 * reflection_line + 0.13 * glint;
	color += iridescence * glaze * grazing * (1.0 - 0.62 * across);

	// A broad polished bevel, a silvered back edge and a moving caustic.
	float thickness = max(1.0, pane.size * 0.076);
	float t = outside / thickness;
	float facet = (0.20 + 0.80 * cut) * (0.32 + 0.68 * grazing);
	float caustic = exp2(-68.0 * sq(t - 0.51 + 0.27 * sin(2.8 * along + turning)));
	float ribs = line(outside - thickness, 0.45) + 0.42 * line(outside - thickness * 0.72, 0.34);
	vec3 flank = mix(backing, tint, 0.16 + 0.61 * facet) * (0.34 + 0.66 * slope);
	flank += tint * (caustic * facet * 0.61 + 0.14 * glint);
	color = mix(color, flank, bevel * 0.88);
	color += mix(tint, vec3(1.0), 0.32) * ribs * (grazing * 0.53 + 0.09);
	return color;
}

// Both sides of the same boundary use the same light source.
vec3 edge_light(Pane pane, float angle, float layer) {
	vec3 tint = spectrum(angle, layer);
	float a = angle + layer * 0.77 + phase * 0.76;
	float grazing = 0.5 + 0.5 * sin(a * 3.0);
	float hot = pow(grazing, 12.0);
	float gain = 0.25 + 0.50 * grazing + 1.25 * hot + 0.72 * pulse(layer);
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
	return light * gain * smoothstep(0.4, 5.5, pane.size);
}

vec3 outside(Pane pane, vec3 original, float angle) {
	float d = max(0.0, pane.gap) / radius;
	float shade = (night ? 0.49 : 0.34) * exp2(-d * (night ? 8.0 : 15.0));
	vec3 env = original * (1.0 - shade);
	env += spectrum(angle, pane.layer) * exp2(-d * 4.1) * (night ? 0.096 : 0.035);
	return env;
}

vec3 tunnel(vec2 p, vec3 original, float angle) {
	// Overlapping corners belong to the smaller mirror. The projected
	// radius bounds the search even where the first two rims cross.
	int hit = 0;
	float r = length(p);
	for (int i = 1; i < plane_count; i++) {
		if (planes[3 * i].w * 2.16 < r) {
			break;
		}
		if (intersect_pane(i, p).gap <= 0.0) {
			hit = i;
		}
	}
	Pane face = intersect_pane(hit, p);
	if (hit == plane_count - 1) {
		return glass(face, r, face.layer, angle) + edge_light(face, angle, face.layer);
	}
	Pane next = intersect_pane(hit + 1, p);
	vec3 color;
	if (face.gap <= 0.0) {
		color = glass(face, next.gap, face.layer, angle);
	} else {
		color = outside(face, original, angle);
	}
	color += edge_light(face, angle, face.layer);
	if (hit == 0) {
		// Silver the incoming sheet progressively. Its entrance follows
		// the moving highlights instead of a full-screen crossfade.
		float sweep = 0.5 + 0.5 * cos(angle * 3.0 - phase * 1.8);
		float entrance = smoothstep(-0.91 + sweep * 0.28, -0.24 + sweep * 0.23, face.layer);
		color = mix(outside(next, original, angle), color, entrance);
	}
	return color + edge_light(next, angle, next.layer);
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
		float j = float(i) - 2.0;
		float delta = 0.044 * sin(arc * 1.94 + phase * 0.76 + j * 0.61);
		float s = abs(cross_track + j * (0.054 + delta) + 0.027 * sin(3.96 * r + phase + j));
		float crest = max(0.0, sin(r * (5.3 + j * 0.81) + 2.12 * phase + 2.37 * j - a));
		float width = max(0.7, radius * 0.003);
		float highlight = line(s * radius, 0.37 * width) + 0.20 * exp2(-0.24 * s * radius);
		thread += (0.067 + 0.46 * crest * crest) * highlight;
		veil += exp2(-s * 28.0) * (0.046 + 0.056 * crest);
	}
	vec3 tint = spectrum(a, 1.55 * r);
	vec3 glint = mix(tint, vec3(1.0), night ? 0.42 : 0.14);
	vec3 light = veil * tint + thread * glint;
	float gain = (0.54 + 0.33 * motion.x + 0.87 * beat) * shine * fade;
	return gain * (night ? light : -0.59 * (vec3(1.06 * (veil + thread)) - light));
}

// The last two panes converge into a small spectral flare. On a white
// surface the colored rays need a dark base under the white-hot center.
vec3 convergence(vec3 color, vec2 p, float amount, float flash) {
	float scale = clamp(min(extent.x, extent.y) / 900.0, 0.72, 2.5);
	vec2 q = p / scale;
	float halo = exp2(-length(p) * 26.0 / max(radius, 1.0)) * amount;
	float vertical = exp2(-abs(q.x + q.y * 0.23) * 1.36 - abs(q.y) * 0.070);
	float horizontal = exp2(-abs(q.y) * 0.97 - abs(q.x) * 0.021);
	float rays = horizontal + vertical * 0.64;
	float star = 0.76 * halo + 0.31 * rays * amount;
	float bloom = exp2(-length(q) * 0.052);
	float flare = flash * (1.38 * rays + bloom);
	vec3 prism = mix(aqua.rgb, indigo.rgb, smoothstep(-72.0, 72.0, q.x));
	if (night) {
		color += mix(aqua.rgb, vec3(1.0), 0.65) * star;
		color += mix(prism, vec3(1.0), 0.39 + 0.56 * bloom) * flare;
	} else {
		color += vec3(star * amount);
		color = mix(color, prism * 0.64, min(0.96, flare * 0.86));
		color += vec3(flash * exp2(-0.36 * length(q)) * 1.54);
	}
	return color;
}

void fragment() {
	vec2 point = UV * extent;
	vec2 p = point - focus;
	float r = length(p);
	float closing = motion.w;
	float flash = exp2(-sq((closing - 0.828) * 12.8));
	if ((plane_count < 2 || r > radius * 4.2) && flash < 0.001) {
		discard;
	}
	vec4 base = protected_ui(SCREEN_UV);
	float mask = free_space(point, SCREEN_UV, base);
	if (mask < 0.001) {
		discard;
	}
	vec3 color = base.rgb;
	float amount = 0.0;
	if (plane_count >= 2) {
		float angle = atan(p.y, p.x + 0.0001);
		color = tunnel(p, base.rgb, angle) + caustics(p);
		amount = (1.0 - smoothstep(2.58, 4.2, r / radius)) * smoothstep(1.0, 18.0, radius);
	}
	color = mix(base.rgb, color, amount);
	color = convergence(color, p, amount, flash);
	COLOR = vec4(color, mask * COLOR.a);
}
