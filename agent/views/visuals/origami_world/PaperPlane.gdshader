shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/origami_world/PaperLight.gdshaderinc"

uniform vec2 extent;
uniform int stage;
uniform vec4 cuts;
uniform vec2 bevels[3];
uniform vec2 angles;
uniform float keel;
uniform vec3 axes[8];
uniform vec3 nose;
uniform vec2 outline[11];
uniform float airborne;
uniform vec4 wake[24];
uniform vec4 wake_bounds;
uniform vec2 wake_time;

struct Facet {
	vec2 q;
	float t;
	int panel;
};

float cross2(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

// Coordinates run backwards from the nose and out towards the wing tip.
// All surfaces use the same origin and agree exactly on the hinge lines.
float inside_face(int panel, vec2 q) {
	float d = cross2(cuts.xy, q);
	float inner = panel % 2 == 0 ? q.y : d;
	float outer = panel % 2 == 0 ? -d : -cross2(cuts.zw, q);
	return min(min(inner, outer), min(extent.x - q.x, 0.5 - q.y));
}

Facet trace_plane(vec2 p) {
	vec3 ray = vec3(p, -camera.w);
	vec3 origin = vec3(0.0, 0.0, camera.w) - nose;
	Facet best = Facet(vec2(0.0), 100.0, -1);
	for (int i = 0; i < 4; i++) {
		vec3 x = axes[2*i], y = axes[2*i+1];
		vec3 normal = cross(x, y);
		float slope = dot(normal, ray);
		if (abs(slope) < 0.000001) { continue; }
		float t = -dot(normal, origin) / slope;
		if (t < 0.0 || t > best.t + 0.000002) { continue; }
		vec3 rel = origin + t * ray;
		vec2 q = vec2(dot(rel, x), dot(rel, y));
		if (inside_face(i, q) < -0.000001) { continue; }
		// At 180 degrees the flap has landed on top of the previous print.
		if (abs(t - best.t) < 0.000002 && i % 2 == 1 && slope * (i < 2 ? 1.0 : -1.0) < 0.0) { continue; }
		best = Facet(q, t, i);
	}
	return best;
}

// Completed flaps are landed. Their visible side is the reflected underside of
// the live screen. Test from the last crease back to the first, in print space.
vec2 print_position(vec2 q, bool front, out float reverse_ink, out float seam) {
	reverse_ink = front ? 0.0 : 1.0;
	seam = 100.0;
	if (front) {
		for (int j = 2; j >= 0; j--) {
			if (j >= stage) { continue; }
			vec2 axis = bevels[j];
			vec2 reflected = 2.0 * dot(q, axis) * axis - q;
			vec2 prev = vec2(0.0, 1.0);
			if (j > 0) { prev = bevels[j-1]; }
			float margin = min(min(extent.x - reflected.x, 0.5 - reflected.y), -cross2(prev, reflected));
			seam = min(seam, abs(margin));
			if (margin >= 0.0) {
				reverse_ink = 1.0;
				return reflected;
			}
		}
	}
	return q;
}

float paper_shadow(int self_id, vec3 point, vec3 key) {
	float shade = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i == self_id) { continue; }
		vec3 x = axes[2*i], y = axes[2*i+1];
		vec3 n = cross(x, y);
		float d = dot(n, key);
		if (abs(d) < 0.0001) { continue; }
		float t = -dot(point, n) / d;
		if (t <= 0.0001) { continue; }
		vec3 q = point + t * key;
		float dist = inside_face(i, vec2(dot(q, x), dot(q, y)));
		float blur = 0.002 + t * 0.23;
		shade = max(shade, smoothstep(-blur, blur, dist) * exp2(-t * 2.0) * smoothstep(0.001, 0.045, t));
	}
	return shade;
}

vec3 shade_plane(Facet hit, vec2 p, vec3 light, float px, bool tall) {
	int side = hit.panel / 2;
	float sign_y = side == 0 ? -1.0 : 1.0;
	vec3 x = axes[hit.panel * 2];
	vec3 y = axes[hit.panel * 2 + 1];
	vec3 normal = -sign_y * cross(x, y);
	vec3 eye = normalize(vec3(-p, camera.w));
	float facing = dot(normal, eye);
	vec3 n = facing < 0.0 ? -normal : normal;
	float back, seam;
	vec2 source = print_position(hit.q, facing > 0.0, back, seam);
	vec2 uv = vec2(1.0 - source.x / extent.x, 0.5 + sign_y * source.y);
	if (tall) { uv = 1.0 - uv.yx; }
	float lod = clamp(log2(max(1.0, hit.t / (camera.z * max(0.02, abs(facing))))) * 0.78, 0.0, 4.0);
	vec4 ink = protected_ui(uv);
	vec3 page = mix(ink.rgb, textureLod(ui, uv, lod).rgb, 0.93 * fold_amount);
	float mask = 1.0 - ink.a * (0.40 - 0.29 * back);
	vec3 key = normalize(vec3(-0.35, -0.69, 0.86));
	float sun = dot(n, key);
	float occlusion = paper_shadow(hit.panel, x * hit.q.x + y * hit.q.y, key);

	vec2 a = x.xy + p * x.z / camera.w;
	vec2 b = y.xy + p * y.z / camera.w;
	float area = abs(cross2(a,b)) * camera.z / hit.t;
	vec2 ratio = area / max(vec2(0.001), vec2(length(b),length(a)));
	float crease_scale = area / max(0.001, length(cuts.x * a + cuts.y * b));
	float border_scale = area / max(0.001, length(cuts.z * a + cuts.w * b));
	float boundary = -cross2(cuts.zw, hit.q) * border_scale;
	float edge = min(boundary, min((extent.x - hit.q.x) * ratio.x, (0.5 - hit.q.y) * ratio.y));
	float crease = abs(cross2(cuts.xy, hit.q)) * crease_scale;
	float center_dist = hit.q.y * ratio.y;
	float bend = angles[side];
	float rim = min(edge, crease + (stage < 3 ? 0.08 * (1.0 - smoothstep(0.32, 0.76, bend)) : 10.0));
	float wing = stage == 3 ? bend : 0.0;
	float spine = smoothstep(0.03, 1.25, keel);
	float ridge = lobe(crease / (px * 1.45)) + 0.31 * lobe(crease / 0.009);
	float joint = smoothstep(0.0, 0.29, bend) * ridge;
	// As the flap touches down, measure the border in the next flat
	// sheet's frame. Its old perimeter becomes a printed seam.
	float landed = stage < 3 ? smoothstep(0.76, 1.0, bend) : 0.0;
	if (landed > 0.0) {
		vec2 axis = cuts.xy;
		vec2 flipped = 2.0 * dot(hit.q, axis) * axis - hit.q;
		bool moving = hit.panel % 2 == 1;
		vec2 base = moving ? flipped : hit.q;
		vec2 flap = moving ? hit.q : flipped;
		vec2 hinge = a * axis.x + b * axis.y;
		vec2 flat_a = moving ? 2.0 * axis.x * hinge - a : a;
		vec2 flat_b = moving ? 2.0 * axis.y * hinge - b : b;
		vec2 flat_ratio = area / max(vec2(0.001), vec2(length(flat_b), length(flat_a)));
		float outside = min((extent.x - base.x) * flat_ratio.x, (0.5 - base.y) * flat_ratio.y);
		float cut = min(min(extent.x - flap.x, 0.5 - flap.y), -cross2(cuts.zw, flap));
		rim = min(min(edge + landed * 0.08, crease), outside + (1.0 - landed) * 0.08);
		edge = rim;
		ratio = mix(ratio, flat_ratio, landed);
		center_dist = mix(center_dist, base.y * flat_ratio.y, landed);
		seam = min(seam, abs(cut) + (1.0 - landed) * 0.04);
		joint *= 1.0 - landed;
	}
	float groove = spine * exp2(-center_dist * 23.0);
	float line = 0.83 * lobe(rim / (px * 1.43)) + 0.25 * lobe(rim / 0.007);
	float score = lobe(seam * min(ratio.x, ratio.y) / (px * 1.4));
	float along = source.x / extent.x;
	float scan = lobe(7.2 * (along - 0.47 - 0.51 * sin(fold_phase * 1.68)));
	float flash = lobe(12.0 * (length(hit.q) - (0.22 + 0.9 * bend))) * sin(bend * PI);
	vec3 gold = vec3(1.0, 0.63, 0.20);
	vec3 foil = mix(light, gold, 0.82 * scan);
	float sheen = lobe(4.0 * (n.x + 0.27 * p.x - 0.28 * sin(fold_phase)));
	float shade = min(0.79, 0.63 * occlusion + 0.57 * groove + 0.24 * (1.0 - wing) * exp2(-crease * 14.0) * bend * (1.0 - landed));
	vec3 result = mix(page, paper.rgb, back * 0.46);
	if (day) {
		result *= mix(vec3(1.0), foil, 0.19 + 0.08 * back) * (0.80 + 0.18 * sun - 0.55 * shade);
		result += mask * (line * 0.69 + 0.30 * joint + 0.05 * sheen + 0.035 * back);
		result -= 0.14 * score + 0.16 * spine * lobe(center_dist / (px * 1.35));
	} else {
		result *= 0.90 + 0.23 * sun;
		result += mask * (0.038 + 0.055 * back + foil * (0.095 + 0.11 * sun + 0.175 * sheen + 0.095 * back));
		result += mask * (0.055 + 0.15 * light) * wing * (0.55 + 0.45 * sun);
		result *= 1.0 - shade;
		result += foil * (0.19 * lobe(edge / 0.024) + 0.12 * score + 0.20 * wing * lobe(crease / 0.024));
		result += mix(foil, vec3(1.0), 0.57) * (line + joint * (0.21 + 0.54 * wing));
		result += gold * (flash * ridge + 0.23 * spine * lobe(center_dist / (1.25 * px)));
		result += foil * 0.18 * lobe((rim - 0.004) / px) + (0.45 + 0.55 * charge) * scan * line;
	}
	return mix(page, result, fold_amount);
}

float star_field(vec2 p, float scale) {
	vec2 cell = floor(p * scale);
	vec2 uv = fract(p * scale) - 0.5;
	vec3 id = fract(cell.xyx * vec3(0.11369, 0.13787, 0.16787));
	id += dot(id, id.yxz + 19.19);
	vec3 h = fract((id.xxy + id.yzz) * id.zyx);
	uv += 0.65 * (h.xy - 0.5);
	float d = dot(uv, uv);
	float energy = smoothstep(0.74, 1.0, h.z) * (0.67 + 0.33 * sin(fold_phase * 1.5 + h.x * 45.0));
	return energy * (0.62 * exp2(-d * 1700.0) + 0.17 * exp2(-d * 104.0));
}

// Each ribbon begins on its own wing and fades back along the actual path.
vec3 slipstream(vec2 screen, float px) {
	vec3 color = vec3(0.0);
	if (any(lessThan(screen, wake_bounds.xy)) || any(greaterThan(screen, wake_bounds.zw))) { return color; }
	float width = px * 1.28 + 0.00064;
	for (int wing = 0; wing < 2; wing++) {
		vec2 a = wing == 0 ? wake[0].xy : wake[0].zw;
		float spark = exp2(-dot(screen - a, screen - a) * 7100.0);
		vec2 plume = vec2(0.0);
		for (int i = 1; i < 24; i++) {
			vec2 b = wing == 0 ? wake[i].xy : wake[i].zw;
			vec2 e = b - a;
			float t = clamp(dot(screen - a, e) / max(dot(e,e), 0.0000001), 0.0, 1.0);
			vec2 q = screen - a - e * t;
			float d = dot(q,q);
			float age = (i == 1 ? t * wake_time.x : float(i-2) + wake_time.x + t) / wake_time.y;
			float strength = max(0.0, 1.0 - age);
			float halo = 0.009 + 0.017 * age;
			float core = 1.0 / (1.0 + d / (width * width));
			// Take the brightest contribution at a bend to avoid a hard
			// seam where a fresh trail passes over an older, dimmer one.
			plume = max(plume, strength * sqrt(strength) * vec2(core, exp2(-d / (halo * halo))));
			a = b;
		}
		vec3 dye = wing == 0 ? vec3(0.22, 0.79, 1.0) : vec3(0.99, 0.46, 0.88);
		color += 0.69 * plume.x * mix(dye, vec3(1.0), 0.42) + 0.42 * plume.y * dye + 0.84 * spark;
	}
	return color;
}

// Distance to the closest projected edge and to the shadow on the desk.
vec2 silhouette(vec2 p) {
	float nearest = 4.0;
	float shade = 4.0;
	bool inside = false;
	vec2 shade_offset = vec2(0.028, 0.136);
	// Test each projected face separately so a doubled layer casts
	// a solid shadow even where the outline crosses itself.
	for (int i = 0; i < 4; i++) {
		bool covered = false;
		int base = (i / 2) * 5;
		vec2 a = outline[base];
		for (int j = 0; j < 4; j++) {
			int corner = (i % 2 == 0 ? 1 : 3) + j;
			vec2 b = j == 3 ? outline[base] : outline[corner == 5 ? 10 : base + corner];
			vec2 e = b-a;
			vec2 proj = e / max(dot(e,e), 0.0000001);
			vec2 q = p-a;
			vec2 gap = q - e * clamp(dot(q,proj),0.0,1.0);
			nearest = min(nearest, dot(gap,gap));
			q -= shade_offset;
			gap = q - e * clamp(dot(q,proj),0.0,1.0);
			shade = min(shade, dot(gap,gap));
			if ((q.y >= 0.0) != (q.y >= e.y) && cross2(e, q) * e.y > 0.0) { covered = !covered; }
			a = b;
		}
		inside = inside || covered;
	}
	float blur = (inside ? 0.0 : sqrt(shade)) + airborne * 0.36;
	return vec2(sqrt(nearest) * camera.z, blur);
}

vec3 sky(vec2 screen, vec3 light, vec2 frag, float px, vec2 distances) {
	vec3 result = studio_light(screen, extent.x, light, distances.y, distances.x, frag);
	if (airborne > 0.0) {
		vec2 drift = 0.085 * nose.xy / (camera.w - nose.z);
		float stars = star_field(screen + drift, 17.0) + 0.52 * star_field(screen + drift * 0.46, 36.0);
		vec3 trail = slipstream(screen, px) * smoothstep(0.30, 0.83, airborne);
		if (day) {
			float dusk = 0.39 + 0.61 * smoothstep(-0.44, 0.32, -screen.y);
			result -= airborne * dusk * vec3(0.23, 0.18, 0.08);
			result += airborne * (0.41 * stars + 0.7 * trail - vec3(0.23, 0.23, 0.15) * visual_peak(trail));
		} else {
			result += airborne * (stars * mix(light,vec3(1.0),0.55) + trail);
		}
	}
	return result;
}

void fragment() {
	bool tall = SCREEN_PIXEL_SIZE.x > SCREEN_PIXEL_SIZE.y;
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	vec2 screen = ((tall ? 1.0 - SCREEN_UV.yx : SCREEN_UV) - 0.5) * extent;
	vec2 p = (screen - camera.xy) / camera.z;
	vec3 light = paper_light(screen);
	vec2 distances = silhouette(p);
	vec3 color = vec3(0.0);
	float sky_weight = 0.0;
	if (distances.x < px * 0.78) {
		vec2 delta = vec2(0.125, 0.375) * px / camera.z;
		for (int i = 0; i < 4; i++) {
			Facet hit = trace_plane(p + delta);
			if (hit.panel < 0) { sky_weight += 0.25; }
			else { color += 0.25 * shade_plane(hit, p + delta, light, px, tall); }
			delta = vec2(-delta.y, delta.x);
		}
	} else {
		Facet hit = trace_plane(p);
		if (hit.panel < 0) { sky_weight = 1.0; }
		else { color = shade_plane(hit, p, light, px, tall); }
	}
	if (sky_weight > 0.0) { color += sky_weight * sky(screen, light, FRAGCOORD.xy, px, distances); }
	vec2 tip = outline[0] * camera.z + camera.xy;
	vec2 gap = screen - tip;
	float glint = 0.93 * lobe(length(gap) / 0.006) + 0.24 * lobe(length(gap) / 0.02);
	float star = lobe(gap.y / px) * lobe(gap.x / 0.022) + lobe(gap.x / px) * lobe(gap.y / 0.009);
	glint += star * (0.29 + 0.18 * charge + 0.09 * sin(4.0 * fold_phase));
	color += smoothstep(0.38, 1.3, keel) * (day ? vec3(0.35) : vec3(1.0, 0.68, 0.31)) * glint;
	COLOR = vec4(color, 1.0);
}
