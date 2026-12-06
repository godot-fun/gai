shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Liquid-chrome surface that melts between six forms, translated from cool-web-fx's "Chrome Blob"
// and organised the way [code]ParticleAssemblyArt[/code] organises its particles: every form is a
// different mapping of the same unit sphere, so any two of them blend without tearing or popping.
//
// The blob itself is the reference's own field: three octaves of
// n(p, t) = sin(2x + t)·cos(3y + .5t)·sin(1.5z + .8t) with the normal rebuilt from two
// neighbouring surface samples, which is the GPU equivalent of computeVertexNormals().
// The other forms are solids that also live on the sphere: a card, a cube and an octahedron are
// box/octahedron projections along the vertex direction, a spike field is the same trig noise
// sharpened by a power, and a globe is a sphere with latitude and longitude ribs.

uniform vec4 chrome_color : source_color = vec4(0.973, 0.976, 0.980, 1.0);
uniform float blob_time = 0.0;
uniform float blob_radius = 1.4;
// One weight per ChromeBlob.Form, in that order: blob, page, block, gem, spike, globe.
uniform float form_weights[6];
// For a metal, albedo is the specular colour, so scaling it scales exactly what the environment
// contributes: that is Godot's stand-in for MeshPhysicalMaterial.envMapIntensity.
uniform float reflection_gain = 1.0;
uniform float metalness : hint_range(0.0, 1.0) = 0.98;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.01;
uniform float clearcoat_value : hint_range(0.0, 1.0) = 1.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.95;

// Half extents of the two boxes, the octahedron's radius, and how far each solid keeps the
// sphere's bulges. A perfectly flat facet mirrors one small patch of the room and reads as a
// window; keeping two thirds of the sphere curves every face enough to look like chrome.
const vec3 PAGE_EXTENTS = vec3(0.74, 1.06, 0.20);
const vec3 BLOCK_EXTENTS = vec3(0.72);
const float GEM_SIZE = 1.06;
const float PAGE_CURVE = 0.34;
const float BLOCK_CURVE = 0.55;
const float GEM_CURVE = 0.55;
// Angular step of the normal sampling: it has to be wider than the finest ripple it measures,
// and wide enough on a faceted form that the facet still spans it.
const float BLOB_STEP = 0.004;
const float PAGE_STEP = 0.05;
const float BLOCK_STEP = 0.05;
const float GEM_STEP = 0.06;
const float SPIKE_STEP = 0.006;
const float GLOBE_STEP = 0.004;

float trig_noise(vec3 p, float t) {
	return sin(2.0 * p.x + t) * cos(3.0 * p.y + 0.5 * t) * sin(1.5 * p.z + 0.8 * t);
}

// ---------------------------------------------------------------- forms ----

vec3 blob_point(vec3 direction, float t) {
	vec3 p = direction * blob_radius;
	float f = 0.30 * trig_noise(0.5 * p, 0.5 * t)
		+ 0.15 * trig_noise(1.2 * p, 0.8 * t)
		+ 0.08 * trig_noise(2.0 * p, 1.2 * t);
	return direction * (blob_radius + f);
}

// Point on an axis-aligned box of the given half extents, along `direction`.
vec3 box_point(vec3 direction, vec3 half_extents) {
	vec3 scaled = abs(direction) / half_extents;
	return direction / max(scaled.x, max(scaled.y, scaled.z));
}

// A perfectly flat face mirrors one patch of the room and reads as a window, so the solids keep a
// third of the blob's wobble on top of their own curvature.
vec3 solid_wobble(vec3 direction, float t) {
	return direction * (0.06 * trig_noise(direction * 2.6, 0.6 * t));
}

vec3 page_point(vec3 direction, float t) {
	return mix(box_point(direction, PAGE_EXTENTS), direction * blob_radius, PAGE_CURVE) + solid_wobble(direction, t);
}

vec3 block_point(vec3 direction, float t) {
	return mix(box_point(direction, BLOCK_EXTENTS), direction * blob_radius, BLOCK_CURVE) + solid_wobble(direction, t);
}

vec3 gem_point(vec3 direction, float t) {
	vec3 octahedron = direction / (abs(direction.x) + abs(direction.y) + abs(direction.z)) * GEM_SIZE;
	return mix(octahedron, direction * blob_radius, GEM_CURVE) + solid_wobble(direction, t);
}

vec3 spike_point(vec3 direction, float t) {
	// The blob's own noise, sharpened into needles: |n|^0.35 keeps the sign and turns the smooth
	// lobes into long spikes.
	// A 3D lattice of sines folded to absolute values: the crests become blunt lobes and the
	// zeros become deep creases, which is what turns a smooth ball into a sea urchin.
	vec3 p = direction * 5.2;
	float lattice = abs(sin(2.3 * p.x + 0.7 * t)) * abs(sin(2.6 * p.y + 0.6 * t)) * abs(sin(2.9 * p.z + 0.5 * t));
	float spike = pow(lattice, 0.28);
	// The envelope has to stay inside the square viewport: a form reaching further than the blob
	// leaves the frame in front of the camera and gets clipped.
	return direction * (blob_radius * (0.72 + 0.62 * spike));
}

vec3 globe_point(vec3 direction) {
	float longitude = atan(direction.z, direction.x);
	float latitude = asin(clamp(direction.y, -1.0, 1.0));
	float ribs = abs(sin(4.0 * longitude)) + abs(sin(5.0 * latitude));
	return direction * (blob_radius * (1.0 + 0.055 * (ribs - 1.0)));
}

vec3 shape_point(int form, vec3 direction, float t) {
	if (form == 1) {
		return page_point(direction, t);
	}
	if (form == 2) {
		return block_point(direction, t);
	}
	if (form == 3) {
		return gem_point(direction, t);
	}
	if (form == 4) {
		return spike_point(direction, t);
	}
	if (form == 5) {
		return globe_point(direction);
	}
	return blob_point(direction, t);
}

// -------------------------------------------------------------- normals ----

// Angular step the normal sampling needs for one form.
float form_step(int form) {
	if (form == 1) {
		return PAGE_STEP;
	}
	if (form == 2) {
		return BLOCK_STEP;
	}
	if (form == 3) {
		return GEM_STEP;
	}
	if (form == 4) {
		return SPIKE_STEP;
	}
	if (form == 5) {
		return GLOBE_STEP;
	}
	return BLOB_STEP;
}

// --------------------------------------------------------------- blend ----

vec3 form_point(vec3 direction, float t) {
	vec3 point = vec3(0.0);
	float total = 0.0;
	for (int form = 0; form < 6; form++) {
		float weight = form_weights[form];
		if (weight <= 0.0) {
			continue;
		}
		point += shape_point(form, direction, t) * weight;
		total += weight;
	}
	return total > 0.0 ? point / total : blob_point(direction, t);
}

// The normal always comes from the blended surface itself, so an in-between shape shades exactly
// as its geometry; only the sampling step is mixed, because a facet needs a wider step than a ripple.
vec3 form_normal(vec3 direction, float t) {
	float step_size = 0.0;
	float total = 0.0;
	for (int form = 0; form < 6; form++) {
		float weight = form_weights[form];
		if (weight <= 0.0) {
			continue;
		}
		step_size += form_step(form) * weight;
		total += weight;
	}
	step_size = total > 0.0 ? step_size / total : BLOB_STEP;
	vec3 helper = abs(direction.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(helper, direction));
	vec3 bitangent = cross(direction, tangent);
	vec3 point = form_point(direction, t);
	vec3 along_tangent = form_point(normalize(direction + tangent * step_size), t);
	vec3 along_bitangent = form_point(normalize(direction + bitangent * step_size), t);
	vec3 rebuilt = normalize(cross(along_tangent - point, along_bitangent - point));
	return dot(rebuilt, direction) < 0.0 ? -rebuilt : rebuilt;
}

void vertex() {
	vec3 direction = normalize(VERTEX);
	VERTEX = form_point(direction, blob_time);
	NORMAL = form_normal(direction, blob_time);
}

void fragment() {
	ALBEDO = chrome_color.rgb * reflection_gain;
	METALLIC = metalness;
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
	CLEARCOAT = clearcoat_value;
	CLEARCOAT_ROUGHNESS = 0.0;
}
