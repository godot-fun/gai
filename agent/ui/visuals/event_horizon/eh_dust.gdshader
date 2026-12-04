// 3D dust along the flight path into the parallel universe. Each instance carries
// its world position in INSTANCE_CUSTOM.xyz and its size in .w; the vertex stage
// projects through the shared universe camera.
shader_type canvas_item;
render_mode blend_add, unshaded, skip_vertex_transform;

uniform vec3 u_cam_pos = vec3(0.0, 6.0, 300.0);
uniform vec3 u_fwd = vec3(0.0, 0.0, -1.0);
uniform vec3 u_right = vec3(1.0, 0.0, 0.0);
uniform vec3 u_up = vec3(0.0, 1.0, 0.0);
uniform vec2 u_tan_half = vec2(0.5, 0.4);
uniform vec2 u_size = vec2(1280.0, 720.0);
uniform float u_px_scale = 500.0;
uniform float u_time = 0.0;

varying vec3 v_col;
varying float v_alpha;

void vertex() {
	vec3 p = INSTANCE_CUSTOM.xyz;
	p.y += sin(u_time * 0.11 + p.x * 0.013) * 3.0;
	vec3 rel = p - u_cam_pos;
	float depth = dot(rel, u_fwd);
	float px = dot(rel, u_right) / (max(depth, 1.0) * u_tan_half.x);
	float py = dot(rel, u_up) / (max(depth, 1.0) * u_tan_half.y);
	vec2 center = vec2((px + 1.0) * 0.5 * u_size.x, (1.0 - py) * 0.5 * u_size.y);
	float point_size = clamp(INSTANCE_CUSTOM.w * u_px_scale / max(depth, 1.0), 1.0, 14.0);
	VERTEX = center + VERTEX * point_size;
	v_col = COLOR.rgb;
	v_alpha = smoothstep(2.0, 18.0, depth) * (1.0 - smoothstep(500.0, 900.0, depth)) * COLOR.a;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = dot(q, q);
	float a = exp(-d * 4.0) * v_alpha;
	COLOR = vec4(v_col * a, 1.0);
}
