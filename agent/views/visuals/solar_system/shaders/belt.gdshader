shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float elapsed;
uniform float flight;
uniform bool light_theme;
varying vec2 offset;
varying float radius;
varying vec3 illumination;
varying float mineral;

void vertex() {
	// A bounded epicycle changes the spacing between neighbours without disturbing the belt.
	vec3 center = MODEL_MATRIX[3].xyz;
	float phase = elapsed * (0.12 + 0.08 * INSTANCE_CUSTOM.z) + TAU * INSTANCE_CUSTOM.y;
	center.xz += normalize(center.xz) * 0.10 * sin(phase);
	center.y += 0.045 * cos(phase);
	vec4 eye = VIEW_MATRIX * vec4(center, 1.0);
	vec4 clip = PROJECTION_MATRIX * eye;
	radius = INSTANCE_CUSTOM.x * VIEWPORT_SIZE.y * 0.5 * PROJECTION_MATRIX[1][1] / max(0.01, clip.w);
	radius *= mix(1.0, 0.44 * smoothstep(0.1, 1.2, length(eye.xyz)), flight);
	offset = VERTEX.xy * (radius + 1.1);
	clip.xy += offset * 2.0 * clip.w / VIEWPORT_SIZE;
	POSITION = clip;
	illumination = normalize((VIEW_MATRIX * vec4(-center, 0.0)).xyz);
	mineral = INSTANCE_CUSTOM.w;
}

void fragment() {
	float r = max(radius, 0.64);
	vec2 p = offset / r;
	float area = min(1.0, radius * radius / (r * r));
	float edge = 1.0 - smoothstep(r - 0.59, r + 0.59, length(offset));
	vec3 normal = vec3(p, sqrt(max(0.0, 1.0 - dot(p, p))));
	float incidence = clamp(dot(normal, illumination), 0.0, 1.0);
	vec3 stone = mix(vec3(0.50, 0.61, 0.78), vec3(1.0, 0.73, 0.50), mineral);
	vec3 lit = stone * (0.78 + 0.45 * incidence);
	ALBEDO = light_theme ? lit * 0.57 : lit;
	ALPHA = area * edge * (0.82 + 0.17 * mineral);
}
