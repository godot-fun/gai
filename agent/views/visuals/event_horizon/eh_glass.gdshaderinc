// Inverse map of a stressed display. All distances use the shorter
// dimension of the overlay, independent of the internal ray-pass scale.
uniform sampler2D glass_noise : repeat_enable, filter_linear_mipmap;
#include "res://agent/views/visuals/event_horizon/eh_fault.gdshaderinc"

struct Sheet {
	vec2 page;
	vec2 lens;
	float edge;
	vec4 fault; // signed distance, slip, propagation, side of the cut
};

#include "res://agent/views/visuals/event_horizon/eh_bend.gdshaderinc"

// Find the edge with the least remaining glass. The span on either
// side of a junction may move as a separate plate.
void glass_cut(inout vec3 cut, float across, float gate, float aperture) {
	float contact = abs(across) - aperture * gate;
	if (contact + 0.05 * (1.0 - gate) < cut.x + 0.05 * (1.0 - cut.y)) {
		cut = vec3(contact, gate, sign(across));
	}
}

vec4 glass_fault(vec2 p, float outer, float r) {
	float load = u_glass.y;
	float angle = atan(p.y, p.x + 1e-6);
	float turn = angle + spoke_twist(angle, r);
	float u = SPOKES * turn / EH_TAU + spoke_offset();
	float k = floor(u + 0.5);
	vec3 axis = spoke(k, r);
	float side = u > axis.x ? 1.0 : -1.0;
	vec3 other = spoke(k + side, r);
	vec3 a = side > 0.0 ? axis : other;
	vec3 b = side > 0.0 ? other : axis;
	float span = (b.x - a.x) * r * EH_TAU / SPOKES;
	float s = (u - a.x) / (b.x - a.x);
	float line = s < 0.5 ? s : s - 1.0;
	vec2 h = s < 0.5 ? a.yz : b.yz;
	float tip = 1.04 - (0.21 + 0.57 * h.x) * smoothstep(0.40 * h.y, 0.72 + 0.28 * h.y, load);
	float front = smoothstep(tip, tip + 0.085, outer);
	float force = smoothstep(0.42, 1.0, load);
	float open = force * (0.00045 + 0.0092 * h.x * h.x) * smoothstep(tip, 1.07, outer);
	vec3 cut = vec3(1.0, 0.0, 1.0);
	glass_cut(cut, line * span, front, open);

	// A diagonal split runs to the next fault and frees a pointed piece.
	vec3 key = eh_hash33(vec3(a.y, b.z, a.z) * 183.0);
	float height = 0.53 + 0.34 * key.x;
	float leaf = key.y > 0.5 ? 1.0 - s : s;
	float diagonal = outer - height - leaf * (0.16 + 0.59 * key.z);
	float joint = smoothstep(0.34 + key.y * 0.30, 0.97, load);
	float split = (diagonal + 0.012 * splinter(key.z * 13.0, s * 7.0)) * min(span, 0.44);
	glass_cut(cut, split, joint, force * (0.0008 + 0.004 * key.r));
	float piece = step(0.0, split) * joint;
	float fork = (leaf - 0.112 - 1.42 * (outer - height - 0.18)) * span;
	float tip2 = smoothstep(height + 0.07, height + 0.14, outer);
	float fork_gate = joint * tip2 * (1.0 - smoothstep(0.7, 0.97, leaf));
	glass_cut(cut, fork, fork_gate, force * 0.0018);
	float chip = step(0.0, -fork) * fork_gate;
	// Hairline cracks branch off the open lips. Gate them by the distance
	// from the junction so their tips travel across the surviving pane.
	float node = 0.52 + 0.27 * a.y;
	float reach = outer - node - leaf * (0.14 - 0.29 * b.y);
	float grain = splinter(key.z * 8.0, r * 72.0);
	float root = abs(0.44 - leaf);
	float branch = reach + 0.053 * splinter(a.z * 14.0, leaf * 4.0) + 0.009 * grain;
	float depth = smoothstep(0.45 + 0.37 * leaf, 1.0, load);
	float secondary = min(1.0, 2.8 * span);
	float tip2_gate = depth * (1.0 - smoothstep(0.51, 0.91, leaf));
	glass_cut(cut, branch * secondary, tip2_gate, 0.00072 * force);
	float v = reach - 0.016 - 0.33 * root + 0.071 * splinter(key.x * 9.0, outer * 6.3) + 0.01 * grain;
	glass_cut(cut, v * secondary, depth * (1.0 - smoothstep(0.07, 0.32, root)), 0.00028 * force);

	// Each loose facet gives way a moment later than its neighbour.
	float let_go = smoothstep(0.512 + 0.066 * key.y, 0.655 + 0.063 * key.y, u_glass.z);
	float lift = force * smoothstep(0.29, 1.05, outer);
	float displacement = lift * (0.48 * (a.z - 0.18) + (0.46 + 0.76 * let_go) * piece - 0.65 * chip);
	return vec4(cut.x, displacement, cut.y, cut.z);
}

Sheet glass_sheet(vec2 uv, vec2 extent) {
	float pull = u_glass.x;
	float phase = u_glass.z;
	vec2 d = (uv - u_bh_uv) * extent;
	float radius = length(d);
	vec2 normal = d / max(0.0001, radius);
	vec2 tangent = vec2(-normal.y, normal.x);
	vec2 bend = glass_bend(uv, extent);
	vec2 page = uv + bend * pull / extent;
	vec2 lens = uv + bend * (0.31 * pull * smoothstep(0.0, 0.28, radius - u_shadow_r * extent.y)) / extent;
	vec2 sign_uv = step(u_bh_uv, page);
	vec2 outward = (page - u_bh_uv) / (sign_uv - u_bh_uv);
	float outer = max(outward.x, outward.y);
	vec4 fault = vec4(1.0, 0.0, 0.0, 0.0);
	if (u_glass.y > 0.001 && outer > 0.19) {
		vec2 p = mix(d, (page - u_bh_uv) * extent, 0.25);
		fault = glass_fault(p, outer, length(p));
		float wind = smoothstep(0.55, 0.7, phase);
		vec2 slip = (normal * (0.061 + 0.066 * wind) - tangent * (0.031 + 0.055 * wind)) * fault.y;
		page += slip / extent;
		lens += slip * 0.69 / extent * smoothstep(0.43, 0.89, outer);
	}
	lens = vec2(1.0) - abs(vec2(1.0) - abs(lens));
	float boundary = glass_rect(page, extent);
	fault.z *= smoothstep(-0.0005, 0.004, boundary);
	return Sheet(page, lens, boundary, fault);
}

// A second, dimmer star field can be seen behind the bending surface.
// Increasing the log-radius offset advects the streaks inwards, so the
// outer corners and the falling glass move at visibly different speeds.
vec3 beyond_glass(vec2 depth, float pixel) {
	float r = max(0.01, length(depth));
	float forward = smoothstep(0.17, 0.87, u_glass.z);
	float shaft = log(r) + 1.75 * forward + 0.4 * u_glass.w;
	float angle = atan(depth.y, depth.x + 1e-6) / EH_TAU;
	float turns = angle + 0.053 * log(r) + 0.08 * u_glass.w;
	float lod = max(0.0, log2(512.0 * pixel / r));
	vec3 wake = textureLod(glass_noise, vec2(4.0 * turns, 0.24 * shaft), lod).rgb;
	float offset = turns + 0.0042 * (wake.g - 0.38);
	vec3 gas = textureLod(glass_noise, vec2(13.0 * offset, 0.18 * shaft), lod + 0.37).rgb;
	vec3 wisps = textureLod(glass_noise, vec2(44.0 * offset + gas.r * 0.13, 0.14 * shaft), lod + 1.5).rgb;
	float energy = smoothstep(0.22, 0.84, wake.r + 0.31 * gas.g);
	float mist = 0.092 * gas.r + 0.14 * wisps.g * wisps.g + 0.31 * pow(gas.g, 3.0);
	float stream = 0.46 * pow(wisps.r, 4.0) + 0.18 * exp(-abs(0.57 - wisps.r) * 81.0);
	float heat = smoothstep(0.22, 0.78, wake.g + 0.37 * sin(2.0 * EH_TAU * turns + 1.06));
	vec3 tint = mix(vec3(0.14, 0.45, 1.0), vec3(1.0, 0.31, 0.055), heat);
	vec2 cell = vec2(593.0 * turns, shaft * 13.0);
	vec3 point = eh_hash33(vec3(mod(floor(cell.x), 593.0), floor(cell.y), 0.51));
	vec2 local = fract(cell) - 0.22 - 0.56 * point.xy;
	float radius = max(0.033, pixel * 77.0 / r);
	float streak = exp(-abs(local.x) / radius - local.y * local.y * 53.0);
	float dust = streak * (0.04 + 1.03 * pow(point.z, 9.0));
	return vec3(0.002, 0.006, 0.019) + tint * (mist + stream) * energy * energy + dust * (tint + 0.32);
}

// Each exposed wall catches a white grazing highlight above a darker
// bevel. Steep faces reflect a displaced, tinted sliver of the disk.
vec3 glass_finish(Sheet sheet, vec2 uv, vec2 extent, vec3 scene, float pixel) {
	float edge = sheet.edge;
	vec4 cut = sheet.fault;
	vec2 depth = (uv - u_bh_uv) * extent;
	vec2 n = depth / max(length(depth), 0.0001);
	float glint = 0.5 + 0.5 * sin(11.0 * n.y + 6.0 * n.x + 17.0 * u_glass.z);
	float blend = smoothstep(-0.32, 0.46, n.x + 0.56 * n.y);
	vec3 tint = mix(vec3(0.17, 0.52, 1.0), vec3(1.0, 0.38, 0.10), blend);
	float edges = smoothstep(0.0, 0.66, u_glass.x);
	vec2 aa = clamp(fwidth(vec2(edge, cut.x)) * 0.78, vec2(0.84 * pixel), vec2(2.15 * pixel));
	float onset = smoothstep(0.0, 0.009, u_glass.x);
	float solid = mix(1.0, smoothstep(-aa.x, aa.x, edge), onset);
	float glass = solid * (1.0 - cut.z * (1.0 - smoothstep(-aa.y, aa.y, cut.x)));
	float face = min(abs(edge), abs(cut.x));
	vec3 dark = vec3(0.0);
	if (glass < 0.999) {
		dark = beyond_glass(depth, pixel) * (1.0 - 0.76 * solid);
	}
	vec3 col = mix(dark, scene, glass);
	float flash = max(0.0, splinter(11.6, length(depth) * 9.0 - u_glass.z * 8.0) + 0.51);
	col = mix(col, col * (1.11 + 0.26 * cut.y) + tint * (0.09 + 0.14 * glint), abs(cut.y) * solid);
	if (face < 0.06) {
		float thick = 0.0032 + 0.010 * glint;
		float shine = max(exp(-abs(edge) / aa.x) * edges, exp(-abs(cut.x) / aa.y) * cut.z);
		float facet = max((1.0 - smoothstep(0.0, thick, abs(edge))) * edges, (1.0 - smoothstep(0.0, thick * 0.47, abs(cut.x))) * cut.z);
		float bevel = exp(-abs(edge + thick) / pixel);
		vec2 reflection_uv = u_bh_uv + depth * (0.49 + 0.18 * glint + 0.08 * cut.w * cut.z) / extent;
		vec2 split = n * (0.0007 + 0.0063 * glint) / extent;
		vec3 reflected;
		reflected.r = textureLod(world_tex, reflection_uv + split, 0.0).r;
		reflected.g = textureLod(world_tex, reflection_uv, 0.0).g;
		reflected.b = textureLod(world_tex, reflection_uv - split, 0.0).b;
		vec3 reflection = eh_to_srgb(eh_aces(reflected));
		float factor = abs(edge) < abs(cut.x) ? 0.76 : 0.68 + 0.28 * cut.w;
		col *= 1.0 - 0.83 * facet;
		col += (tint * 0.16 + reflection * 0.83) * facet;
		col += (0.60 + tint * 0.58) * factor * shine * (0.17 + 0.74 * flash + 0.16 * glint);
		// Distinct reflection and transmission on the two polished lips.
		float skin = smoothstep(-thick - pixel, -thick + pixel, edge) * (1.0 - solid);
		float fringe = 0.5 + 0.5 * cos(1450.0 * edge - glint * 4.0);
		col += tint * edges * (0.11 * exp(-abs(edge) * 72.0) + 0.58 * bevel * glint);
		col += (0.11 + 0.21 * glint) * skin * edges * (reflection * fringe + (1.0 - tint) * (1.0 - fringe));
	}
	return col;
}
