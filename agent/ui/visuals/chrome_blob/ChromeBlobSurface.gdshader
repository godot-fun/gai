shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Liquid-chrome metaball surface, translated from cool-web-fx's "Chrome Blob".
//
// The reference displaces a 64×64 SphereGeometry(1.4) on the CPU every frame with three octaves
// of n(p, t) = sin(2x + t)·cos(3y + .5t)·sin(1.5z + .8t), then calls computeVertexNormals().
// Here the same field is evaluated per vertex (cheaper and seam-free) and the normal is rebuilt
// from two neighbouring samples of the displaced surface, which is what computeVertexNormals()
// approximates with face averaging.

uniform vec4 chrome_color : source_color = vec4(0.973, 0.976, 0.980, 1.0);
uniform float blob_time = 0.0;
uniform float blob_radius = 1.4;
// The reference drifts envMapIntensity on a sine (2 ± .5). Metal tint scales every reflection,
// so the equivalent knob is the albedo of a metalness-.98 surface.
uniform float reflection_gain = 1.0;
uniform float metalness : hint_range(0.0, 1.0) = 0.98;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.01;
uniform float clearcoat_value : hint_range(0.0, 1.0) = 1.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.95;

float trig_noise(vec3 p, float t) {
	return sin(2.0 * p.x + t) * cos(3.0 * p.y + 0.5 * t) * sin(1.5 * p.z + 0.8 * t);
}

float displacement(vec3 p, float t) {
	return 0.30 * trig_noise(0.5 * p, 0.5 * t)
		+ 0.15 * trig_noise(1.2 * p, 0.8 * t)
		+ 0.08 * trig_noise(2.0 * p, 1.2 * t);
}

// Unit direction pushed out to the blob's surface: p·(1 + f/|p|) in the source, which is exactly
// radius + f along the radial direction.
vec3 blob_surface(vec3 direction, float t) {
	return direction * (blob_radius + displacement(direction * blob_radius, t));
}

void vertex() {
	vec3 direction = normalize(VERTEX);
	vec3 point = blob_surface(direction, blob_time);
	vec3 helper = abs(direction.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(helper, direction));
	vec3 bitangent = cross(direction, tangent);
	const float STEP = 0.004;
	vec3 along_tangent = blob_surface(normalize(direction + tangent * STEP), blob_time);
	vec3 along_bitangent = blob_surface(normalize(direction + bitangent * STEP), blob_time);
	vec3 rebuilt = normalize(cross(along_tangent - point, along_bitangent - point));
	// cross(tangent, bitangent) is the radial direction, so this only guards degeneracies.
	if (dot(rebuilt, direction) < 0.0) {
		rebuilt = -rebuilt;
	}
	VERTEX = point;
	NORMAL = rebuilt;
}

void fragment() {
	// For a metal, ALBEDO is the specular colour, so scaling it scales exactly what the
	// environment contributes: that is Godot's stand-in for MeshPhysicalMaterial.envMapIntensity.
	ALBEDO = chrome_color.rgb * reflection_gain;
	METALLIC = metalness;
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
	CLEARCOAT = clearcoat_value;
	CLEARCOAT_ROUGHNESS = 0.0;
}
