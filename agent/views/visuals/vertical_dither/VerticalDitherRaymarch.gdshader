shader_type canvas_item;
render_mode blend_disabled, unshaded;

// Pass 1 of the vertical-bar dither: raymarch the silhouette's signed distance field extruded into
// a slab, while the slab slowly tumbles. R carries lighting, G carries backdrop occlusion.
//
// Ported from the standalone CodeRabbit recreation (statico/cool-web-fx, Unlicense). Their scene
// is a Unicorn Studio WebGL embed; the constants below are the compiled shader's values, except
// the slab half-thickness, which is padded so a text glyph reads as a chunky slab.

uniform sampler2D sdf_tex : filter_linear, repeat_disable;
uniform float glyph_time = 0.0;
uniform float sdf_size = 256.0;
uniform float sdf_spread = 40.0;
// Glyph field uv scale: uv = xy * sdf_scale + 0.5.
uniform float sdf_scale = 0.42;
uniform float half_thickness = 0.16;
// Orthographic camera half-extent (zoom).
uniform float view_extent = 2.4;

const float SPIN_SPEED = 0.44;
const float SPIN_SCALE = 0.7;
const float SPIN_AMPLITUDE = 0.55;
const float BASE_TILT = 0.30;
const int RAY_STEPS = 96;
const float RAY_EPSILON = 0.0008;
const float RAY_FAR = 4.0;
const float CAMERA_DEPTH = 2.2;
const float NORMAL_EPSILON = 0.0015;

vec3 rotate_x(vec3 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

vec3 rotate_y(vec3 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

// Signed distance of the silhouette at an object-space xy, decoded from the baked field.
float sd_2d(vec2 xy) {
	vec2 uv = xy * sdf_scale + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 1.0;
	}
	float stored = texture(sdf_tex, uv).r;
	float distance_scale = 2.0 * sdf_spread / (sdf_size * sdf_scale);
	return (0.5 - stored) * distance_scale;
}

// opExtrusion: the 2D field extruded into a slab of half-height h along z.
float op_extrusion(vec3 p, float field, float h) {
	vec2 w = vec2(field, abs(p.z) - h);
	return min(max(w.x, w.y), 0.0) + length(max(w, vec2(0.0)));
}

vec3 object_position(vec3 p) {
	// A gentle swing at the layer's speed, kept as an oscillation so a text glyph never turns
	// fully edge-on the way the original artwork could.
	float angle = sin(glyph_time * SPIN_SPEED * SPIN_SCALE) * SPIN_AMPLITUDE;
	return rotate_x(rotate_y(p, angle), BASE_TILT);
}

float map(vec3 p) {
	p = object_position(p);
	return op_extrusion(p, sd_2d(p.xy), half_thickness);
}

vec3 calc_normal(vec3 p) {
	vec2 e = vec2(NORMAL_EPSILON, 0.0);
	return normalize(vec3(
		map(p + e.xyy) - map(p - e.xyy),
		map(p + e.yxy) - map(p - e.yxy),
		map(p + e.yyx) - map(p - e.yyx)));
}

void fragment() {
	// Orthographic camera looking down -z. Godot's UV runs downward and so does the baked field,
	// so the walk is built straight from UV; the tilt is negated to keep the slab leaning the same
	// way it does in the browser's y-up space.
	vec2 plane = (UV - 0.5) * view_extent;
	vec3 origin = vec3(plane, CAMERA_DEPTH);
	vec3 direction = vec3(0.0, 0.0, -1.0);
	float travel = 0.0;
	float nearest = RAY_FAR;
	float luminance = 0.0;
	bool hit = false;
	for (int step = 0; step < RAY_STEPS; step++) {
		float field = map(origin + direction * travel);
		nearest = min(nearest, field);
		if (field < RAY_EPSILON) {
			hit = true;
			break;
		}
		travel += field;
		if (travel > RAY_FAR) {
			break;
		}
	}
	if (hit) {
		vec3 position = origin + direction * travel;
		vec3 normal = calc_normal(position);
		vec3 light = normalize(vec3(0.45, 0.7, 0.85));
		float diffuse = clamp(dot(normal, light), 0.0, 1.0);
		// Light a narrow strip on the face just inside the original contour. Grazing
		// normals alone would highlight the entire extruded wall of a flat-sided slab.
		vec3 local_pos = object_position(position);
		float face = smoothstep(half_thickness - 0.012, half_thickness, local_pos.z);
		float rim = face * smoothstep(-0.055, 0.0, sd_2d(local_pos.xy));
		float key = 0.42 - 0.22 * plane.y + 0.08 * plane.x;
		float wall_light = 0.32 + 0.22 * diffuse;
		float face_light = 0.42 + key * diffuse;
		luminance = mix(wall_light, face_light, face) + 0.24 * rim;
	}
	// Missed rays still tell us how close they came. Feather over ~2.5 grid cells
	// without blurring the foreground or sampling the SDF again.
	float occlusion = 1.0 - smoothstep(0.0, 0.05 * view_extent, nearest);
	COLOR = vec4(clamp(luminance, 0.0, 1.0), occlusion, 0.0, 1.0);
}
