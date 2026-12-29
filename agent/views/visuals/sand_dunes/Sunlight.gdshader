shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/sand_dunes/DuneField.gdshaderinc"

uniform sampler2D terrain : repeat_disable, filter_linear;

float height_at(vec2 uv) {
	vec2 enc = textureLod(terrain, uv, 0.0).rg;
	return unpack_height(enc);
}

void fragment() {
	vec2 e = vec2(0.025, 0.0);
	vec2 size = FIELD_SIZE;
	float h = height_at(UV);
	vec3 n = normalize(vec3(height_at(UV - e / size) - height_at(UV + e / size), 2.0 * e.x,
	                        height_at(UV - e.yx / size) - height_at(UV + e.yx / size)));
	vec3 sun = normalize(SUN_DIRECTION);
	// Integrate the highest occlusion angle seen towards the sun. Shorter
	// steps near the origin keep the sharp contact shadow under the crest.
	float blocker = 1.0;
	float column = 0.0;
	for (int i = 1; i <= 80; i++) {
		float d = float(i) * (0.035 + 0.0014 * float(i));
		float clearance = h + d * sun.y - height_at(UV + sun.xz * d / size);
		blocker = min(blocker, (clearance + 0.007) / d);
		column = max(column, -clearance);
		if (h + column + d * sun.y > 2.0) {
			break;
		}
	}
	// Approximate sky accessibility using two rings of evenly spaced probes.
	// Subtract the tangent plane to distinguish concave troughs from slopes.
	float cavity = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.785398;
		vec2 direction = vec2(cos(angle), sin(angle));
		float plane = dot(direction, n.xz);
		float near_h = (height_at(UV + direction * 0.31 / size) - h) * n.y / 0.31 + plane;
		float far_h = (height_at(UV + direction * 1.35 / size) - h) * n.y / 1.35 + plane;
		cavity += clamp(max(near_h, far_h), 0.0, 1.0);
	}
	float sky = exp(-0.21 * cavity);
	// The blue channel also stores the depth of the umbra above shaded
	// terrain. Sunlit samples need only their surface visibility.
	float visibility = smoothstep(-0.055, 0.066, blocker);
	float shadow = visibility > 0.0 ? 0.5 + 0.5 * visibility : 0.5 - column / SHADOW_RANGE;
	COLOR = vec4(n.xz * 0.5 + 0.5, shadow, sky);
}
