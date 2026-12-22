shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float blob_time;
uniform vec4 liquid_state; // phase, volume correction, curl and drift
uniform vec3 flow_axis;
uniform float rest_radius = 1.35;
uniform mat3 studio_frame;
uniform float shutter = 0.0;
uniform vec4 previous_liquid;
uniform mat3 previous_studio;
uniform mat3 to_previous;
uniform float separation = 1.0;
// The wake follows the drop in local space. The drag follows the
// moving skin in material space. Their fourth components store age.
uniform vec4 wake;
uniform vec4 ripple = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 previous_wake;
uniform vec4 previous_ripple;
uniform vec4 drops[10]; // stage-space centre and radius, largest first
uniform vec2 drop_axes[10]; // transverse and axial scale, volume preserving
uniform mat3 body_frame; // local to stage rotation, independent of arrival scale
uniform float blob_radius = 1.4;
// ChromeBlob.Form order: liquid, page, block, gem, spikes, globe.
uniform float form_weights[6];
uniform vec4 accent_color : source_color;
uniform vec3 dial_light; // screen direction and smoothed typing activity
uniform bool light_mode;
uniform float reflection_gain = 1.0;
uniform float metalness = 0.98;
uniform float roughness_value = 0.01;
uniform float specular_value = 0.95;

varying float occlusion;
varying vec3 shutter_travel;
varying vec3 dial_travel;
varying vec3 sphere_coord;
varying float bead;
varying vec3 stage_point;
varying vec4 tangent_plane;

mat2 rotate(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

#include "ChromeBlobLiquid.gdshaderinc"

vec3 blob_point(vec3 d) {
	return d * liquid_field(d).w;
}

// A rounded box with even sampling along the bevels. Shape before stretching
// so the thin page still has enough vertices along its edge.
vec3 rounded_box(vec3 d) {
	vec3 p = d * d;
	p *= p;
	return d * pow(dot(p, p), -0.125);
}

vec3 page_point(vec3 d, float t) {
	vec3 p = rounded_box(d) * vec3(0.94, 1.24, 0.22);
	p.z += 0.18 * sin(p.y * 2.25 + p.x * 1.4 + 0.62 * t) + 0.12 * p.x * p.y;
	p.y -= 0.09 * p.x * p.x;
	return p;
}

vec3 block_point(vec3 d, float t) {
	vec3 p = mix(rounded_box(d), d * blob_radius, 0.12);
	return p * (1.0 + 0.024 * sin(p.x * 3.1 + 0.4 * t) * cos(p.y * 3.3 + p.z * 2.9 - 0.56 * t));
}

float soft_max(float a, float b, float bevel) {
	float h = max(bevel - abs(a - b), 0.0);
	return max(a, b) + h * h * 0.25 / bevel;
}

// A support plane is stored as (normal, dot(normal, direction)). Carrying
// the gradient through each bevel lets the fragment shader resolve polished
// cuts that are much finer than a mesh cell, even during a slow turn.
vec4 bevel(vec4 a, vec4 b, float width) {
	float h = clamp(0.5 + 0.5 * (a.w - b.w) / width, 0.0, 1.0);
	vec4 plane = mix(b, a, h);
	plane.w += width * h * (1.0 - h);
	return plane;
}

vec4 octagon(vec3 d, mat2 frame) {
	vec2 p = frame * d.xz;
	vec2 axis = abs(p.x) > abs(p.y) ? vec2(sign(p.x), 0.0) : vec2(0.0, sign(p.y));
	vec2 corner = sign(p) * 0.707107;
	vec2 a = transpose(frame) * axis;
	vec2 b = transpose(frame) * corner;
	return bevel(vec4(a.x, 0.0, a.y, dot(p, axis)), vec4(b.x, 0.0, b.y, dot(p, corner)), 0.018);
}

// A brilliant cut with eight main facets, star facets under the table
// and sixteen narrower facets on either side of the girdle.
vec4 gem_cut(vec3 d) {
	vec4 y = vec4(0.0, 1.0, 0.0, d.y);
	vec4 a = octagon(d, mat2(1.0));
	vec4 b = octagon(d, rotate(PI / 8.0));
	vec4 half_cut = bevel(octagon(d, rotate(PI / 16.0)), octagon(d, rotate(-PI / 16.0)), 0.012);
	vec4 cut = bevel(half_cut * 1.0196, 2.06 * y, 0.012);
	cut = bevel(cut, a * 0.970 + 1.064 * y, 0.012);
	cut = bevel(cut, b * 0.752 + 1.38 * y, 0.014);
	cut = bevel(cut, half_cut * 1.002 + 0.71 * y, 0.011);
	cut = bevel(cut, half_cut * 1.005 - 0.54 * y, 0.011);
	cut = bevel(cut, b * 0.949 - 1.016 * y, 0.012);
	cut = bevel(cut, a * 0.911 - 0.94 * y, 0.012);
	return mix(cut, vec4(d, 1.0), 0.12);
}

vec3 gem_point(vec3 d) {
	vec3 p = d * (1.495 / gem_cut(d).w);
	p.y += 0.21;
	return p;
}

// Smooth peaks on the 42 directions of a subdivided icosahedron. Fold into
// an octant and evaluate all cyclic permutations of each direction at once.
vec4 peaks(vec3 p, vec3 axis) {
	vec3 cosines = vec3(dot(p, axis), dot(p, axis.zxy), dot(p, axis.yzx));
	vec3 w = exp2(61.0 * (cosines - 1.0));
	return vec4(w.x * axis + w.y * axis.zxy + w.z * axis.yzx, dot(w, vec3(1.0)));
}

// Store the radius and its gradient together. At full extension the
// fragment normal follows the curved peak instead of the mesh triangles.
vec4 spike_field(vec3 d, float t) {
	float twist = 0.26 * sin(t * 0.59);
	mat2 turn = rotate(d.y * twist);
	vec3 p = d;
	p.xz = turn * d.xz;
	vec3 a = abs(p);
	vec3 poles = exp2(61.0 * (a - 1.0));
	vec4 field = vec4(poles, dot(poles, vec3(1.0)));
	field += peaks(a, vec3(0.0, 0.5257311, 0.8506508));
	field += peaks(a, vec3(0.3090170, 0.8090170, 0.5));
	// Include the nearest neighbouring peaks across the fold planes.
	field += peaks(a, vec3(-0.3090170, 0.8090170, 0.5));
	vec3 slope = 61.0 * log(2.0) * field.xyz * sign(p);
	slope.y += twist * dot(slope.xz, vec2(-p.z, p.x));
	slope.xz = transpose(turn) * slope.xz;
	float peak = field.w;
	float cube = peak * peak * peak;
	float profile = peak * (0.67 + 0.33 * cube);
	float phase = 4.5 * d.y + 3.7 * d.x + 1.5 * t;
	float height = 0.49 + 0.065 * sin(phase);
	vec3 gradient = slope * height * (0.67 + 1.32 * cube);
	gradient += vec3(3.7, 4.5, 0.0) * (0.065 * cos(phase) * profile);
	return vec4(gradient, 1.11 + height * profile);
}

float meridians(vec3 d) {
	float radial = length(d.xz);
	float angle = atan(d.z, d.x + 0.00001);
	float latitude = atan(d.y, max(radial, 0.00001));
	float lon = pow(abs(cos(angle * 6.0)), 12.0) * smoothstep(0.13, 0.43, radial);
	float lat = pow(abs(cos(latitude * 6.0)), 12.0);
	return lon + lat - lon * lat;
}

vec3 globe_point(vec3 d) {
	return d * (blob_radius - 0.012 * meridians(d));
}

vec3 shape_point(int form, vec3 d, float t) {
	if (form == 1) {
		return page_point(d, t);
	}
	if (form == 2) {
		return block_point(d, t);
	}
	if (form == 3) {
		return gem_point(d);
	}
	if (form == 4) {
		return d * spike_field(d, t).w;
	}
	if (form == 5) {
		return globe_point(d);
	}
	return blob_point(d);
}

// Advance the top of a page first, form a block from its corner, and
// draw the gem upwards. Only the current weights enter the calculation:
// redirecting an unfinished morph keeps each point exactly where it was.
const vec3 FLOW[6] = {
	vec3(0.0), vec3(0.19, 1.08, 0.14), vec3(-0.70, -0.68, 0.58),
	vec3(0.21, 0.89, -0.43), vec3(0.71, -0.32, -0.64), vec3(-0.82, 0.46, 0.33)
};

vec3 form_point(vec3 d, float t) {
	vec3 p = vec3(0.0);
	float total = 0.0;
	float square_sum = 0.0;
	for (int i = 0; i < 6; i++) {
		if (form_weights[i] > 0.0) {
			vec3 point = shape_point(i, d, t);
			if (form_weights[i] >= 1.0) {
				return point;
			}
			float w = form_weights[i] * exp2(dot(FLOW[i], d));
			p += point * w;
			total += w;
			square_sum += w * w;
		}
	}
	total = max(total, 0.00001);
	float liquid = 1.0 - square_sum / (total * total);
	float phase = dot(d, vec3(3.4, 6.2, -1.6)) - 4.2 * t + sin(d.z * 3.1 + t);
	return p / total + d * (0.061 * liquid * sin(phase));
}

void surface(vec3 d, out vec3 center, out vec3 normal, out float visibility) {
	vec3 helper = abs(d.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(helper, d));
	vec3 bitangent = cross(d, tangent);
	// Symmetric samples of the blended surface keep the reflection continuous
	// across the longitude seam and throughout the entire morph.
	float step_size = 0.009 + 0.015 * form_weights[3] + 0.009 * form_weights[4];
	vec3 tx = tangent * step_size;
	vec3 ty = bitangent * step_size;
	center = form_point(d, blob_time);
	vec3 u = form_point(normalize(d + tx), blob_time);
	vec3 v = form_point(normalize(d - tx), blob_time);
	vec3 w = form_point(normalize(d + ty), blob_time);
	vec3 h = form_point(normalize(d - ty), blob_time);
	normal = normalize(cross(u - v, w - h));
	float valley = dot(u + v + w + h - 4.0 * center, normal) / (step_size * step_size);
	visibility = 1.0 - 0.43 * smoothstep(0.0, 14.0, valley);
}

// These surfaces are radial, so the same direction locates the skin
// beneath each droplet. Preserve the sharp cut and the thin page.
float liquid_weight() {
	return form_weights[0] + form_weights[2] + form_weights[4] + form_weights[5];
}

// An axial stretch and its inverse keep the visible skin, contact
// distance and reflected image on exactly the same ellipsoid.
vec3 axial_scale(vec3 p, vec3 axis, vec2 scale) {
	return p * scale.x + axis * (dot(axis, p) * (scale.y - scale.x));
}

vec4 drop_surface(vec3 offset, int i) {
	vec3 axis = normalize(drops[i].xyz);
	vec2 inv_scale = 1.0 / drop_axes[i];
	vec3 q = axial_scale(offset, axis, inv_scale);
	vec3 slope = axial_scale(q, axis, inv_scale);
	float r = length(q);
	if (r < 0.00001) {
		return vec4(axis, -drops[i].w);
	}
	float factor = 1.0 / length(slope);
	return vec4(slope * factor, (r - drops[i].w) * r * factor);
}

// Lift both sides of the contact before resolving the common normal.
float neck(float gap, float radius) {
	float reach = radius * (1.50 + 0.28 * (1.0 - separation));
	float w = max(1.0 - max(gap, 0.0) / reach, 0.0);
	return 0.32 * reach * w * w;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	sphere_coord = d;
	shutter_travel = vec3(0.0);
	dial_travel = vec3(0.0);
	tangent_plane = vec4(0.0, 0.0, 0.0, -8.0);
	float liquid = liquid_weight();
	liquid *= liquid;
	// Only the orbiting MultiMesh supplies an angular speed.
	bead = float(INSTANCE_CUSTOM.z > 0.0);
	if (bead > 0.5) {
		vec4 drop = drops[INSTANCE_ID];
		vec3 axis = normalize(drop.xyz);
		vec2 axes = drop_axes[INSTANCE_ID];
		VERTEX = drop.xyz + drop.w * axial_scale(d, axis, axes);
		NORMAL = normalize(axial_scale(d, axis, 1.0 / axes));
		occlusion = 0.58 + 0.42 * smoothstep(-0.75, 0.24, dot(d, axis));
		stage_point = VERTEX;
	}

	// Both meshes sample the same skin. The smaller beads need only the
	// orbit above, since their reflection is already close to a pixel.
	if (bead < 0.5 || (liquid > 0.0 && INSTANCE_ID < 4)) {
		vec3 local = transpose(body_frame) * VERTEX;
		vec3 skin, skin_normal;
		float shade;
		surface(bead < 0.5 ? d : normalize(local), skin, skin_normal, shade);
		tangent_plane = vec4(body_frame * skin_normal, dot(skin_normal, skin));
		if (bead > 0.5) {
			float gap = dot(local - skin, skin_normal);
			VERTEX += NORMAL * (liquid * neck(gap, drops[INSTANCE_ID].w));
			stage_point = VERTEX;
		} else {
			if (shutter > 0.0) {
				vec3 local_travel;
				shutter_travel = reflected_travel(d, transpose(body_frame) * CAMERA_POSITION_WORLD, local_travel);
				dial_travel = mat3(VIEW_MATRIX) * body_frame * local_travel;
			}
			VERTEX = skin;
			NORMAL = skin_normal;
			occlusion = shade;
			if (liquid > 0.0) {
				for (int i = 0; i < 4; i++) {
					vec3 delta = body_frame * VERTEX - drops[i].xyz;
					if (length(delta) < 3.5 * drops[i].w) {
						VERTEX += NORMAL * (liquid * neck(drop_surface(delta, i).w, drops[i].w));
					}
				}
			}
			stage_point = body_frame * VERTEX;
		}
	}
}

#include "ChromeBlobStudio.gdshaderinc"

// Opposite slopes catch different parts of the studio along the two lips
// of an engraving. Filter each lip separately at subpixel widths.
vec3 cut_slope(float x, float width, float bevel) {
	vec2 axis = vec2(dFdx(x), -dFdy(x));
	float outer = strip(x - width, bevel, 0.0036);
	float inner = strip(x + width, bevel, 0.0036);
	float slope = (outer - inner) / max(length(axis), 0.00001);
	return vec3(axis * slope, outer + inner);
}

// Coverage, specular catchlight and local scatter of a narrow engraving.
// Delay the inlays until the solids have taken shape. All coordinates live
// on the sculpture, so orbiting the camera never drags a mark off its face.
vec3 inlay(vec3 d, out vec3 slope) {
	slope = vec3(0.0);
	vec3 ink = vec3(0.0);
	if (form_weights[1] > 0.4) {
		vec3 p = rounded_box(d);
		p.x *= sign(d.z);
		float border = soft_max(abs(p.x), abs(p.y), 0.20) - 0.805;
		float frame = smoothstep(0.4, 0.89, form_weights[1]);
		ink.x += 0.72 * strip(border, 0.004, 0.003) * frame;
		slope += 0.48 * cut_slope(border, 0.006, 0.0032) * frame;
		// Read one line at a time. The leading end reflects the key light.
		for (int i = 0; i < 3; i++) {
			float row = float(i);
			float span = i == 0 ? 0.80 : (i == 1 ? 1.24 : 1.02);
			float u = (p.x + 0.62) / span;
			float v = p.y - 0.48 + 0.14 * row;
			float thickness = i == 0 ? 0.012 : 0.008;
			float cap = strip(u - 0.5, 0.5, 0.005);
			float stroke = strip(v, thickness, 0.004) * cap;
			float start = 0.46 + 0.09 * row + 0.17 * clamp(u, 0.0, 1.0);
			float reveal = smoothstep(start, start + 0.16, form_weights[1]);
			slope += 0.56 * cut_slope(v, thickness, 0.004) * cap * reveal;
			float dist = u + row - (mod(blob_time * 1.33, 3.6) - 0.3);
			float head = exp2(-36.0 * dist * dist);
			ink += vec3(stroke, head * stroke, 0.48 * head * exp2(-460.0 * v * v)) * reveal;
		}
	}
	if (form_weights[2] > 0.4) {
		vec3 coords = rounded_box(d);
		vec3 p = abs(coords);
		vec2 face = p.x > max(p.y, p.z) ? coords.zy : (p.y > p.z ? coords.xz : coords.xy);
		vec2 q = abs(face);
		float edge = soft_max(q.x, q.y, 0.29) - 0.76;
		float bevel = strip(edge, 0.005, 0.004);
		float angle = 1.64 * blob_time + dot(coords, vec3(0.23, 0.17, 0.28));
		float along = dot(face, vec2(cos(angle), sin(angle))) / max(length(face), 0.01);
		float head = smoothstep(0.86, 1.0, along);
		float mask = smoothstep(0.4, 0.96, form_weights[2]);
		slope += 0.48 * cut_slope(edge, 0.006, 0.0032) * mask;
		ink += vec3(0.74 * bevel, head * bevel, 0.34 * head * exp2(-535.0 * edge * edge)) * mask;
	}
	if (form_weights[5] > 0.4) {
		float radial = length(d.xz);
		float latitude = atan(d.y, max(radial, 0.00001));
		float lng = atan(d.z, d.x + 0.00001);
		vec2 grid = vec2(sin(lng * 6.0) * radial, sin(latitude * 6.0));
		float longitude_line = strip(grid.x, 0.022, 0.009) * smoothstep(0.13, 0.30, radial);
		float latitude_line = strip(grid.y, 0.022, 0.009);
		float node = length(grid);
		float signal = 0.5 + 0.5 * cos(5.0 * d.x + 4.8 * d.y - 2.5 * blob_time);
		float light = (1.0 - smoothstep(0.035, 0.078, node)) * (0.36 + signal * 0.64);
		float line = strip(node - 0.102, 0.014, 0.009) + max(latitude_line, longitude_line);
		// Two antipodal signals follow the 30-degree parallels.
		float angle = 1.22 * blob_time;
		vec3 relay = vec3(0.8660254 * cos(angle), 0.5, 0.8660254 * sin(angle));
		float distance_sq = max(0.0, 2.0 - 2.0 * abs(dot(relay, d)));
		float pulse = 1.0 - smoothstep(0.00010, 0.00046, distance_sq);
		light += pulse + latitude_line * exp2(-9.0 * distance_sq);
		ink += vec3(line, light, exp2(-203.0 * distance_sq)) * smoothstep(0.4, 0.96, form_weights[5]);
	}
	return clamp(ink, 0.0, 1.0);
}

// Both sides of a liquid bridge evaluate the same smooth union. Carry
// the unperturbed tangent plane across the triangle so the highlight can
// flow uninterrupted from the large surface to the much smaller drop.
void contact_normal(mat3 view, inout vec3 n, inout vec3 film_coord, inout float wet, inout float shade) {
	float fluid = liquid_weight();
	float skin_gap = dot(tangent_plane.xyz, stage_point) - tangent_plane.w;
	if (fluid > 0.0 && skin_gap < 0.36) {
		for (int i = 0; i < 4; i++) {
			vec3 offset = stage_point - drops[i].xyz;
			float radius = drops[i].w;
			if (dot(offset, offset) > 16.0 * radius * radius) {
				continue;
			}
			float reach = radius * (1.46 + 0.28 * (1.0 - separation));
			vec4 drop = drop_surface(offset, i);
			float gap = drop.w;
			float zone = max(skin_gap, gap) / reach;
			if (zone < 1.5) {
				float coupling = fluid * fluid * (1.0 - smoothstep(0.63, 1.5, zone));
				float h = smoothstep(-reach, reach, skin_gap - gap);
				vec3 joined = mix(tangent_plane.xyz, drop.xyz, h);
				if (dot(joined, joined) > 0.000001) {
					n = normalize(mix(n, view * normalize(joined), coupling));
				}
				film_coord = mix(film_coord, normalize(transpose(body_frame) * stage_point), coupling);
				wet *= 1.0 - coupling;
				shade = mix(shade, 1.0 - 0.84 * h * (1.0 - h), coupling);
			}
		}
	}
}

// Signed impact distance and first-hit normal. Fade a reflection as
// its footprint falls below a pixel, including at grazing angles.
vec4 mirror_hit(vec3 ray, vec3 to_center, float radius, float spread) {
	float along = dot(to_center, ray);
	vec3 offset = ray * along - to_center;
	float impact = length(offset);
	float aa = max(0.14 * radius, spread * along);
	float cover = smoothstep(0.0, 0.55 * radius, along);
	cover *= 1.0 - smoothstep(radius - aa, radius + aa, impact);
	cover *= min(1.0, radius / aa);
	cover *= smoothstep(radius, 1.26 * radius, length(to_center));
	float depth = sqrt(max(radius * radius - impact * impact, 0.0));
	return vec4((offset - ray * depth) / max(radius, impact), cover);
}

vec4 nearby_mirror(vec3 ray, vec3 normal, inout float shade, out vec3 point) {
	point = stage_point;
	float spread = 0.54 * length(fwidth(ray));
	vec4 hit = vec4(0.0);
	if (bead < 0.5) {
		for (int i = 0; i < 4; i++) {
			vec3 axis = normalize(drops[i].xyz);
			vec2 inv_scale = 1.0 / drop_axes[i];
			vec3 dir = normalize(axial_scale(ray, axis, inv_scale));
			vec3 centre = axial_scale(drops[i].xyz - stage_point, axis, inv_scale);
			vec4 other = mirror_hit(dir, centre, drops[i].w, spread);
			float distance_to_drop = max(length(centre) / drops[i].w, 1.0);
			// The solid angle of the bead limits how much sky the skin sees.
			vec3 offset = drops[i].xyz - stage_point;
			float facing = max(0.0, dot(normal, offset) / max(length(offset), 0.00001));
			shade *= 1.0 - 0.68 * facing / (distance_to_drop * distance_to_drop);
			// Once joined, the two surfaces share one reflection.
			float elevation = (dot(tangent_plane.xyz, drops[i].xyz) - tangent_plane.w) / drops[i].w;
			float extent = length(axial_scale(tangent_plane.xyz, axis, drop_axes[i]));
			float detached = smoothstep(0.32, 1.23, elevation - extent);
			other.w *= mix(0.85, 0.08, smoothstep(1.6, 7.5, distance_to_drop));
			other.w *= mix(1.0, detached, liquid_weight());
			if (other.w > hit.w) {
				point = drops[i].xyz + drops[i].w * axial_scale(other.xyz, axis, drop_axes[i]);
				hit = vec4(normalize(axial_scale(other.xyz, axis, inv_scale)), other.w);
			}
		}
	} else if (form_weights[0] < 1.0) {
		// Solid forms use a fitted ellipsoid. Liquid uses the actual folds.
		vec3 shape = vec3(1.30 + 0.09 * form_weights[5] - 0.12 * (form_weights[2] + form_weights[4]));
		shape = mix(shape, vec3(1.01, 1.30, 0.29), form_weights[1]);
		shape = mix(shape, vec3(1.40, 0.94, 1.40), form_weights[3]);
		vec3 p = transpose(body_frame) * stage_point;
		vec3 dir = normalize((transpose(body_frame) * ray) / shape);
		hit = mirror_hit(dir, -p / shape, 1.0, spread);
		point = body_frame * (hit.xyz * shape);
		hit.xyz = body_frame * normalize(hit.xyz / shape);
	}
	return hit;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 d = normalize(sphere_coord);
	float edge = 0.0;
	float radius = 0.0;
	vec3 skin_gradient = vec3(0.0);
	vec3 current = d;
	if (form_weights[0] > 0.58 && bead < 0.5) {
		vec4 field = sampled_skin(d, liquid_state, wake, ripple, current);
		radius = field.w;
		skin_gradient = body_frame * radial_normal(d, field) / radius;
		vec3 skin = mat3(VIEW_MATRIX) * normalize(skin_gradient);
		n = normalize(mix(n, skin, smoothstep(0.58, 1.0, form_weights[0])));
	}
	if (form_weights[3] > 0.0 && bead < 0.5) {
		vec3 facet = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * gem_cut(d).xyz);
		n = normalize(mix(n, facet, form_weights[3]));
		// Only a changing surface normal can catch this fine edge light.
		edge = form_weights[3] * smoothstep(2.0, 11.0, length(fwidth(n)) / max(length(fwidth(d)), 0.0001));
	}
	if (form_weights[4] > 0.30 && bead < 0.5) {
		vec4 field = spike_field(d, blob_time);
		vec3 peak = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * radial_normal(d, field));
		n = normalize(mix(n, peak, smoothstep(0.30, 1.0, form_weights[4])));
	}
	float shade = occlusion;
	float wet = smoothstep(0.58, 1.0, form_weights[0]) * (1.0 - bead);
	float valley = 1.0 - smoothstep(1.11, 1.51, radius);
	shade *= 1.0 - wet * (0.23 * valley - 0.047);
	vec3 film_coord = mix(d, current, wet);
	contact_normal(mat3(VIEW_MATRIX), n, film_coord, wet, shade);
	NORMAL = n;
	vec3 reflected = reflect(-VIEW, n);
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflected;
	vec3 r = studio_direction(ray);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 radiance = exposed_light(r, reflected, mat3(VIEW_MATRIX) * stage_point, facing, shade);
	float footprint = length(fwidth(ray));
	float liquid = smoothstep(0.75, 1.0, form_weights[0]);
	if (liquid > 0.0) {
		vec3 origin = bead > 0.5 ? transpose(body_frame) * stage_point : d * radius;
		vec3 contact;
		vec4 fold = fold_hit(origin, ray, footprint, dot(ray, skin_gradient), contact);
		if (fold.w > 0.0) {
			vec3 return_ray = studio_direction(reflect(ray, fold.xyz));
			vec3 secondary = (0.52 + 0.44 * bead) * bounce_light(return_ray, contact) + vec3(0.004, 0.010, 0.023);
			radiance = mix(radiance, secondary, fold.w * liquid * (0.76 + 0.17 * bead));
		}
	}
	vec3 contact_point;
	vec4 hit = nearby_mirror(ray, mat3(INV_VIEW_MATRIX) * n, shade, contact_point);
	hit.w *= 1.0 - bead * liquid;
	if (hit.w > 0.0) {
		vec3 bounce = studio_direction(reflect(ray, hit.xyz));
		radiance = mix(radiance, bounce_light(bounce, contact_point), hit.w * 0.76);
	}
	float rim = pow(1.0 - facing, 3.5);
	float film = 1.50 + 0.14 * sin(4.7 * film_coord.x - 6.5 * film_coord.y + 0.79 * blob_time) + 0.37 * film_coord.z;
	// As the surface stretches, a film riding on it becomes thinner.
	float area = radius * radius * length(skin_gradient);
	float strain = log2(max(area / (rest_radius * rest_radius), 0.5));
	float pattern = 0.09 * sin(dot(film_coord, vec3(3.4, -4.2, 3.1)) + 0.42 * blob_time);
	float thickness = 1.49 + 0.28 * film_coord.z + pattern - 0.086 * strain;
	film = mix(film, thickness, wet);
	vec3 spectral = 0.5 + 0.5 * cos(film * sqrt(1.35 + facing * facing) * vec3(9.66, 11.65, 13.67));
	float angle = 0.042 + (light_mode ? 0.32 : 0.44) * (1.0 - facing);
	radiance *= mix(vec3(1.0), spectral * vec3(1.08, 0.83, 1.35) + vec3(0.54, 0.66, 0.78), angle);
	radiance += spectral * (0.19 + 0.40 * rim) * angle * angle;
	radiance += edge * (vec3(0.034, 0.053, 0.082) + 0.09 * spectral);
	radiance += vec3(0.55, 0.75, 1.0) * rim * (light_mode ? 0.08 : 1.38);
	vec3 silver = 1.0 - exp(-radiance * shade * reflection_gain);
	if (light_mode) {
		float shoulder = smoothstep(0.041, 0.17, facing) * (1.0 - smoothstep(0.20, 0.48, facing));
		silver = mix(silver, vec3(0.79, 0.88, 0.99), shoulder * (0.075 + 0.062 * r.y));
		silver = mix(silver, vec3(0.053, 0.105, 0.17), 0.69 * rim);
	}
	if (bead < 0.5) {
		vec3 slope;
		vec3 lines = inlay(d, slope);
		if (slope.z > 0.001) {
			// Blend reflected light by coverage. Blending the normals directly
			// would turn a subpixel bevel into a flickering row of highlights.
			vec3 lip = normalize(n - vec3(slope.xy, 0.0) * (0.37 * facing / slope.z));
			vec3 light = bounce_light(studio_direction(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, lip)), stage_point);
			silver = mix(silver, 1.0 - exp(-light * shade * reflection_gain), min(slope.z, 1.0));
		}
		vec3 engraving = mix(vec3(0.66, 0.84, 1.0), accent_color.rgb, 0.52);
		float luster = smoothstep(-0.2, 0.65, sin(3.8 * d.x + 2.8 * d.y + 1.3 * blob_time));
		engraving = mix(engraving, vec3(1.0), luster * 0.64);
		silver = mix(silver, engraving * (1.0 - 0.84 * silver.g), 0.88 * lines.x);
		vec3 lamp = mix(accent_color.rgb, vec3(0.42, 0.72, 1.0), 0.18);
		silver = mix(silver, lamp, 0.41 * lines.z);
		silver = mix(silver, mix(lamp, vec3(1.0), 0.65), lines.y);
	}
	EMISSION = OUTPUT_IS_SRGB ? silver : pow(silver, vec3(2.2));
	ALBEDO = vec3(0.17, 0.195, 0.268);
	METALLIC = metalness;
	ROUGHNESS = 0.081 + roughness_value;
	SPECULAR = specular_value;
}
